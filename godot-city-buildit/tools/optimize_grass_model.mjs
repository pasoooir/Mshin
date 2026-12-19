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

await document.transform(flatten());
const grassNodes = root.listNodes().filter((node) => node.getMesh());
if (grassNodes.length !== 9436) {
  throw new Error(`Expected 9,436 grass source nodes after removing the soil plane, found ${grassNodes.length}.`);
}

// Keep a deterministic, evenly sampled set of source grass meshes. The source
// is a 2 m patch; spread only their positions into an 8 m cluster while keeping
// each blade's local geometry, orientation, scale and material unchanged.
const keepCount = 64;
const selected = new Set();
for (let i = 0; i < keepCount; i++) {
  selected.add(grassNodes[Math.floor(i * grassNodes.length / keepCount)]);
}
const translations = new Map();
let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
for (const node of grassNodes) {
  const matrix = node.getMatrix();
  const t = matrix && matrix.length === 16
    ? [matrix[12], matrix[13], matrix[14]]
    : node.getTranslation();
  translations.set(node, { matrix: matrix ? Array.from(matrix) : null, translation: Array.from(t) });
  minX = Math.min(minX, t[0]); maxX = Math.max(maxX, t[0]);
  minZ = Math.min(minZ, t[2]); maxZ = Math.max(maxZ, t[2]);
}
const centerX = (minX + maxX) * 0.5;
const centerZ = (minZ + maxZ) * 0.5;
for (const node of grassNodes) {
  if (!selected.has(node)) {
    node.dispose();
    continue;
  }
  const saved = translations.get(node);
  if (saved.matrix) {
    const matrix = saved.matrix;
    matrix[12] = (saved.translation[0] - centerX) * 4.0;
    matrix[14] = (saved.translation[2] - centerZ) * 4.0;
    node.setMatrix(matrix);
  } else {
    const t = saved.translation;
    node.setTranslation([(t[0] - centerX) * 4.0, t[1], (t[2] - centerZ) * 4.0]);
  }
}

await document.transform(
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
await mkdir(outputDir, { recursive: true });
await io.write(outputGlb, document);
await writeFile(path.join(outputDir, "OPTIMIZATION.txt"),
  "Generated from assets/3d/Textures/scene.gltf + scene.bin.\n" +
  "The single Soil base plane is omitted so roads, buildings, plots, beach and water remain independently rendered.\n" +
  "64 evenly sampled source grass meshes are spread to an 8 m cluster using node world translations; blade geometry/material are preserved.\n" +
  "The source grass base-color uses the repository's existing Grass.png texture.\n" +
  `Vertices: ${position.getCount()}\nPrimitives: ${meshes[0].listPrimitives().length}\n`);
console.log(`Optimized 8 m grass cluster: ${outputGlb}; nodes=${meshNodes.length}; vertices=${position.getCount()}`);
