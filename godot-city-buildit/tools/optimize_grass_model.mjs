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
const grassTexture = path.join(sourceDir, "Grass.png");
await readFile(grassTexture);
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

await document.transform(
  dedup(),
  flatten(),
  join({ keepNamed: false }),
  weld(),
  quantize(),
  prune(),
);

const meshNodes = root.listNodes().filter((node) => node.getMesh());
const meshes = root.listMeshes();
if (meshNodes.length !== 1 || meshes.length !== 1 || meshes[0].listPrimitives().length !== 1) {
  throw new Error(`Grass optimization did not collapse to one mesh/primitive (nodes=${meshNodes.length}, meshes=${meshes.length}, primitives=${meshes[0]?.listPrimitives().length ?? 0}).`);
}
const primitive = meshes[0].listPrimitives()[0];
const position = primitive.getAttribute("POSITION");
if (!position || position.getCount() < 1000) {
  throw new Error("Optimized grass mesh has no meaningful vertex data.");
}
await mkdir(outputDir, { recursive: true });
await io.write(outputGlb, document);
await writeFile(path.join(outputDir, "OPTIMIZATION.txt"),
  "Generated from assets/3d/Textures/scene.gltf + scene.bin.\n" +
  "The single Soil base plane is intentionally omitted so roads, buildings, plots, beach and water remain independently rendered.\n" +
  "All grass geometry is flattened and joined into one mesh; the source grass material uses the repository's existing Grass.png texture.\n" +
  `Vertices: ${position.getCount()}\n` +
  `Primitives: ${meshes[0].listPrimitives().length}\n`);
console.log(`Optimized grass model: ${outputGlb}; nodes=${meshNodes.length}; vertices=${position.getCount()}`);

// Regeneration is triggered by the dedicated GitHub Actions workflow.
