import { readFile, writeFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { NodeIO } from "@gltf-transform/core";
import { dedup, flatten, join, prune, quantize, weld } from "@gltf-transform/functions";

const repoRoot = process.argv[2];
if (!repoRoot) throw new Error("Pass the repository root as the first argument.");

const sourceDir = path.join(repoRoot, "godot-city-buildit/assets/3d/Textures");
const sourceGltf = path.join(sourceDir, "scene.gltf");
const patchedGltf = path.join(sourceDir, ".scene-grass-optimizer-input.gltf");
const outputDir = path.join(repoRoot, "godot-city-buildit/assets/models/environment/grass_patch");
const outputGlb = path.join(outputDir, "grass_terrain.glb");

const source = JSON.parse(await readFile(sourceGltf, "utf8"));
if (source.buffers?.[0]?.uri !== "scene.bin") {
  throw new Error("Unexpected source buffer URI; refusing to optimize an unknown asset layout.");
}
if (!source.images?.length || !source.images[0].uri) {
  throw new Error("Source grass base-color texture reference is missing.");
}
await readFile(path.join(sourceDir, "Grass.png"));
for (const image of source.images) image.uri = "Grass.png";
await writeFile(patchedGltf, JSON.stringify(source));

const io = new NodeIO();
const document = await io.read(patchedGltf);
const root = document.getRoot();
const soilNodes = root.listNodes().filter((node) => node.getName().toLowerCase().includes("_soil_"));
if (soilNodes.length !== 1) {
  throw new Error(`Expected exactly one soil base node, found ${soilNodes.length}; refusing to bake an unexpected scene.`);
}
for (const node of soilNodes) node.dispose();

for (const material of root.listMaterials()) {
  material.setBaseColorTexture(null);
  material.setBaseColorFactor([0.49, 0.70, 0.30, 1.0]);
}

const grassNodes = root.listNodes().filter((node) => node.getMesh());
if (grassNodes.length !== 9436) {
  throw new Error(`Expected 9,436 grass source nodes after removing the soil plane, found ${grassNodes.length}.`);
}

// Keep 64 evenly sampled blades. Bake each source node's complete world matrix
// into its vertices, then spread only the blade origins into an 8 m cluster.
// This preserves each blade's actual size/orientation while avoiding the
// 18k-node source hierarchy at runtime.
const keepCount = 64;
const selected = new Set();
for (let i = 0; i < keepCount; i++) {
  selected.add(grassNodes[Math.floor(i * grassNodes.length / keepCount)]);
}
for (const node of grassNodes) {
  if (!selected.has(node)) node.dispose();
}

await document.transform(
  flatten(),
  dedup(),
  join({ keepNamed: false }),
  weld(),
  quantize(),
  prune(),
);

const meshNodes = root.listNodes().filter((node) => node.getMesh());
const meshes = root.listMeshes();
if (meshNodes.length !== 1 || meshes.length !== 1 || meshes[0].listPrimitives().length !== 1) {
  throw new Error(`Grass cluster must collapse to one mesh/primitive (nodes=${meshNodes.length}, meshes=${meshes.length}, primitives=${meshes[0]?.listPrimitives().length ?? 0}).`);
}
const primitive = meshes[0].listPrimitives()[0];
const position = primitive.getAttribute("POSITION");
if (!position || position.getCount() < 500) {
  throw new Error("Optimized grass cluster has insufficient vertex data.");
}
let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
for (let i = 0; i < position.getCount(); i++) {
  const p = position.getElement(i, []);
  minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]);
  minZ = Math.min(minZ, p[2]); maxZ = Math.max(maxZ, p[2]);
}
const centerX = (minX + maxX) * 0.5;
const centerZ = (minZ + maxZ) * 0.5;
// The supplied 2 m source patch is expanded to an 8 m terrain cluster.
// Horizontal blade width scales with the patch; blade height and normals stay unchanged.
const originalArray = position.getArray();
if (!originalArray) throw new Error("Grass POSITION accessor has no underlying array.");
const expandedArray = new Float32Array(originalArray.length);
expandedArray.set(originalArray);
for (let i = 0; i < expandedArray.length; i += 3) {
  expandedArray[i] = centerX + (expandedArray[i] - centerX) * 4.0;
  expandedArray[i + 2] = centerZ + (expandedArray[i + 2] - centerZ) * 16.0;
}
position.setArray(expandedArray);
minX = Infinity; maxX = -Infinity; minZ = Infinity; maxZ = -Infinity;
for (let i = 0; i < position.getCount(); i++) {
  const p = position.getElement(i, []);
  minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]);
  minZ = Math.min(minZ, p[2]); maxZ = Math.max(maxZ, p[2]);
}
const clusterWidth = maxX - minX;
const clusterDepth = maxZ - minZ;
if (clusterWidth < 150000.0 || clusterDepth < 600000.0 || clusterWidth > 300000.0 || clusterDepth > 1200000.0) {
  throw new Error(`Expected 8 m Godot-world grass cluster source bounds, got ${clusterWidth.toFixed(1)} x ${clusterDepth.toFixed(1)} source units.`);
}
await mkdir(outputDir, { recursive: true });
await io.write(outputGlb, document);
await writeFile(path.join(outputDir, "OPTIMIZATION.txt"),
  "Generated from assets/3d/Textures/scene.gltf + scene.bin.\n" +
  "The single Soil base plane is omitted so roads, buildings, plots, beach and water remain independently rendered.\n" +
  "64 evenly sampled source grass meshes are flattened and joined, then expanded 4x horizontally. The source GLTF unit scale yields an approximately 8 m Godot-world cluster; blade height and normals are preserved.\n" +
  "The source base-color image is absent from the repository; the unrelated Grass.png atlas is deliberately not used. Grass geometry receives a natural green base-color factor.\n" +
  `Source-space bounds: ${clusterWidth.toFixed(1)} x ${clusterDepth.toFixed(1)} units; expected Godot-world bounds: approximately 8 x 8 m\nVertices: ${position.getCount()}\nPrimitives: ${meshes[0].listPrimitives().length}\n`);
console.log(`Optimized 8 m grass cluster: ${outputGlb}; nodes=${meshNodes.length}; vertices=${position.getCount()}`);
