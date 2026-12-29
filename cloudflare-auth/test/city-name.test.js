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

test("allows a player to rename their city and atomically releases the old unique name", async () => {
  const { coordinator, files } = createCoordinator();
  assert.equal((await register(coordinator, 100001, "Mshin 2040")).status, 200);
  assert.equal((await register(coordinator, 100001, "mshin 2040")).status, 200);
  const rename = await register(coordinator, 100001, "Harbor 2041");
  assert.equal(rename.status, 200);
  assert.equal((await rename.json()).city_name, "Harbor 2041");
  assert.equal(files.get("players/100001.json").city_name, "Harbor 2041");
  assert.equal(files.get("players/100001.json").game_state.game.city_name, "Harbor 2041");
  const names = files.get("city-names/index.json").names;
  assert.equal(names["mshin 2040"], undefined);
  assert.equal(names["harbor 2041"].player_id, 100001);
  const occupiedName = await register(coordinator, 100002, "Occupied Harbor");
  assert.equal(occupiedName.status, 200);
  const duplicateRename = await register(coordinator, 100001, "Occupied Harbor");
  assert.equal(duplicateRename.status, 409);
  assert.equal((await duplicateRename.json()).error, "city_name_taken");
  assert.equal(files.get("players/100001.json").city_name, "Harbor 2041");
  assert.equal(files.get("city-names/index.json").names["harbor 2041"].player_id, 100001);
  const releasedName = await register(coordinator, 100003, "Mshin 2040");
  assert.equal(releasedName.status, 200);
});

test("accepts any non-empty city name up to 15 Unicode characters", async () => {
  for (const validName of ["Harbor", "2040", "AB", "City 2040 !!!", "🏙️", "A#@! 123"]) {
    const { coordinator } = createCoordinator();
    const response = await register(coordinator, 100001, validName);
    assert.equal(response.status, 200, validName);
  }
  const { coordinator: secondCoordinator } = createCoordinator();
  for (const invalid of ["", "                 ", "1234567890123456"]) {
    const response = await register(secondCoordinator, 100001, invalid);
    assert.equal(response.status, 400, invalid);
  }
  const unicode = await register(secondCoordinator, 100001, "تهران۱۴۰۵");
  assert.equal(unicode.status, 200);
  assert.equal((await unicode.json()).city_name, "تهران۱۴۰۵");
});
