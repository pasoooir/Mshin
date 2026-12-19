import { readFile, writeFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { NodeIO } from "@gltf-transform/core";
import { dedup, join, prune, quantize, weld } from "@gltf-transform/functions";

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
const worldData = new Map();
let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
for (const node of grassNodes) {
  const matrix = Array.from(node.getWorldMatrix());
  let sumX = 0, sumZ = 0, vertexCount = 0;
  for (const primitive of node.getMesh().listPrimitives()) {
    const position = primitive.getAttribute("POSITION");
    if (!position) continue;
    for (let i = 0; i < position.getCount(); i++) {
      const p = position.getElement(i, []);
      const x = matrix[0] * p[0] + matrix[4] * p[1] + matrix[8] * p[2] + matrix[12];
      const z = matrix[2] * p[0] + matrix[6] * p[1] + matrix[10] * p[2] + matrix[14];
      sumX += x;
      sumZ += z;
      vertexCount++;
    }
  }
  if (vertexCount === 0) throw new Error(`Grass source node ${node.getName()} has no POSITION vertices.`);
  const center = [sumX / vertexCount, sumZ / vertexCount];
  worldData.set(node, { matrix, center });
  minX = Math.min(minX, center[0]); maxX = Math.max(maxX, center[0]);
  minZ = Math.min(minZ, center[1]); maxZ = Math.max(maxZ, center[1]);
}
const centerX = (minX + maxX) * 0.5;
const centerZ = (minZ + maxZ) * 0.5;
const scene = root.listScenes()[0];
if (!scene) throw new Error("Source GLTF has no scene.");
const identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

for (const node of grassNodes) {
  if (!selected.has(node)) {
    node.dispose();
    continue;
  }
  const { matrix, center } = worldData.get(node);
  const targetX = (center[0] - centerX) * 4.0;
  const targetZ = (center[1] - centerZ) * 4.0;
  const deltaX = targetX - center[0];
  const deltaZ = targetZ - center[1];

  for (const primitive of node.getMesh().listPrimitives()) {
    const position = primitive.getAttribute("POSITION");
    if (position) {
      for (let i = 0; i < position.getCount(); i++) {
        const p = position.getElement(i, []);
        const x = p[0], y = p[1], z = p[2];
        p[0] = matrix[0] * x + matrix[4] * y + matrix[8] * z + matrix[12] + deltaX;
        p[1] = matrix[1] * x + matrix[5] * y + matrix[9] * z + matrix[13];
        p[2] = matrix[2] * x + matrix[6] * y + matrix[10] * z + matrix[14] + deltaZ;
        position.setElement(i, p);
      }
    }
    const normal = primitive.getAttribute("NORMAL");
    if (normal) {
      for (let i = 0; i < normal.getCount(); i++) {
        const n = normal.getElement(i, []);
        const nx = matrix[0] * n[0] + matrix[4] * n[1] + matrix[8] * n[2];
        const ny = matrix[1] * n[0] + matrix[5] * n[1] + matrix[9] * n[2];
        const nz = matrix[2] * n[0] + matrix[6] * n[1] + matrix[10] * n[2];
        const length = Math.hypot(nx, ny, nz) || 1;
        normal.setElement(i, [nx / length, ny / length, nz / length]);
      }
    }
  }
  scene.addChild(node);
  node.setMatrix(identity);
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
const positions = position.getArray();
let boundsMinX = Infinity, boundsMaxX = -Infinity, boundsMinZ = Infinity, boundsMaxZ = -Infinity;
for (let i = 0; i < positions.length; i += 3) {
  boundsMinX = Math.min(boundsMinX, positions[i]);
  boundsMaxX = Math.max(boundsMaxX, positions[i]);
  boundsMinZ = Math.min(boundsMinZ, positions[i + 2]);
  boundsMaxZ = Math.max(boundsMaxZ, positions[i + 2]);
}
const clusterWidth = boundsMaxX - boundsMinX;
const clusterDepth = boundsMaxZ - boundsMinZ;
if (clusterWidth < 6.0 || clusterDepth < 6.0 || clusterWidth > 10.0 || clusterDepth > 10.0) {
  throw new Error(`Expected 8 m grass cluster bounds, got ${clusterWidth.toFixed(3)} x ${clusterDepth.toFixed(3)} m.`);
}
await mkdir(outputDir, { recursive: true });
await io.write(outputGlb, document);
await writeFile(path.join(outputDir, "OPTIMIZATION.txt"),
  "Generated from assets/3d/Textures/scene.gltf + scene.bin.\n" +
  "The single Soil base plane is omitted so roads, buildings, plots, beach and water remain independently rendered.\n" +
  "64 evenly sampled source grass meshes are world-transform-baked into one 8 m cluster; blade size, orientation and material are preserved.\n" +
  "The source grass base-color uses the repository's existing Grass.png texture.\n" +
  `Bounds: ${clusterWidth.toFixed(3)} x ${clusterDepth.toFixed(3)} m\nVertices: ${position.getCount()}\nPrimitives: ${meshes[0].listPrimitives().length}\n`);
console.log(`Optimized 8 m grass cluster: ${outputGlb}; nodes=${meshNodes.length}; vertices=${position.getCount()}`);
