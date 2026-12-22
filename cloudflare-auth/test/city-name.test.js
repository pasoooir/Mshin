import test from "node:test";
import assert from "node:assert/strict";
import { MshinApiCoordinator } from "../src/api.js";

function createCoordinator() {
  const files = new Map();
  const store = {
    async verifyPrivateRepository() { return { private: true }; },
    async readJson(path) {
      const value = files.get(path);
      return value === undefined ? null : structuredClone(value);
    },
    async writeMany(entries) {
      for (const entry of entries) files.set(entry.path, structuredClone(entry.value));
      return { files: entries.map(entry => entry.path) };
    }
  };
  const coordinator = new MshinApiCoordinator({}, {});
  coordinator.getStore = async () => store;
  return { coordinator, files };
}

async function register(coordinator, playerId, cityName) {
  return coordinator.fetch(new Request("https://api.example/v1/city/name", {
    method: "POST",
    headers: { "content-type": "application/json", "x-mshin-player-id": String(playerId) },
    body: JSON.stringify({ city_name: cityName })
  }));
}

test("registers a city name and atomically reserves it for one player", async () => {
  const { coordinator, files } = createCoordinator();
  const first = await register(coordinator, 100001, "Harbor 2040");
  assert.equal(first.status, 200);
  assert.equal((await first.json()).city_name, "Harbor 2040");
  assert.equal(files.get("players/100001.json").city_name, "Harbor 2040");
  assert.equal(files.get("city-names/index.json").names["harbor 2040"].player_id, 100001);

  const duplicate = await register(coordinator, 100002, "harbor 2040");
  assert.equal(duplicate.status, 409);
  assert.equal((await duplicate.json()).error, "city_name_taken");
  assert.equal(files.has("players/100002.json"), false);
});

test("allows an idempotent retry by the same player but prevents renaming", async () => {
  const { coordinator } = createCoordinator();
  assert.equal((await register(coordinator, 100001, "Mshin 2040")).status, 200);
  assert.equal((await register(coordinator, 100001, "mshin 2040")).status, 200);
  const rename = await register(coordinator, 100001, "Harbor 2041");
  assert.equal(rename.status, 409);
  assert.equal((await rename.json()).error, "city_name_already_set");
});

test("requires both letters and numbers and accepts Unicode city names", async () => {
  const { coordinator } = createCoordinator();
  for (const invalid of ["Harbor", "2040", "AB", "City 2040 !!!", ""]) {
    const response = await register(coordinator, 100001, invalid);
    assert.equal(response.status, 400, invalid);
  }
  const valid = await register(coordinator, 100001, "تهران ۱۴۰۵");
  assert.equal(valid.status, 200);
  assert.equal((await valid.json()).city_name, "تهران ۱۴۰۵");
});
