import test from "node:test";
import assert from "node:assert/strict";
import { GitHubJsonStore } from "../src/github-json-store.js";

test("calls the platform fetch function with its required global receiver", async () => {
  const originalFetch = globalThis.fetch;
  const receivers = [];
  const requestHeaders = [];
  globalThis.fetch = async function (url, init) {
    receivers.push(this);
    requestHeaders.push(init.headers);
    if (String(url).endsWith("/git/ref/heads/main")) {
      return Response.json({ object: { sha: "commit-sha" } });
    }
    return Response.json({ private: true });
  };
  try {
    const store = new GitHubJsonStore({
      repository: "pasoooir/mshin-player-data",
      token: "test-token-that-is-long-enough-for-validation",
      branch: "main"
    });
    const result = await store.verifyPrivateRepository();
    assert.equal(result.private, true);
    assert.equal(result.branch, "main");
    assert.equal(receivers.length, 2);
    assert.ok(receivers.every(receiver => receiver === globalThis));
    assert.ok(requestHeaders.every(headers => headers["user-agent"] === "Mshin-Cloudflare-Player-Storage/1.0"));
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("accepts only a private repository with an existing configured branch", async () => {
  const calls = [];
  const store = new GitHubJsonStore({
    repository: "pasoooir/mshin-player-data",
    token: "test-token-that-is-long-enough-for-validation",
    branch: "main",
    fetchImpl: async (url) => {
      calls.push(String(url));
      if (String(url).endsWith("/git/ref/heads/main")) {
        return Response.json({ object: { sha: "commit-sha" } });
      }
      return Response.json({ private: true });
    }
  });
  const result = await store.verifyPrivateRepository();
  assert.equal(result.private, true);
  assert.equal(result.branch, "main");
  assert.equal(calls.length, 2);
});

test("rejects a public repository before any player data access", async () => {
  let calls = 0;
  const store = new GitHubJsonStore({
    repository: "pasoooir/mshin-player-data",
    token: "test-token-that-is-long-enough-for-validation",
    fetchImpl: async () => { calls += 1; return Response.json({ private: false }); }
  });
  await assert.rejects(store.verifyPrivateRepository(), /github_json_repository_must_be_private/);
  assert.equal(calls, 1);
});

test("rejects traversal and malformed repository names", async () => {
  const store = new GitHubJsonStore({
    repository: "pasoooir/mshin-player-data",
    token: "test-token-that-is-long-enough-for-validation",
    fetchImpl: async () => { throw new Error("must_not_fetch"); }
  });
  await assert.rejects(store.readJson("../players/100001.json"), /invalid_json_storage_path/);
  assert.throws(() => new GitHubJsonStore({
    repository: "pasoooir/../public",
    token: "test-token-that-is-long-enough-for-validation"
  }), /invalid_github_json_repository/);
});


test("returns null only when the requested Contents API path is missing", async () => {
  const calls = [];
  const store = new GitHubJsonStore({
    repository: "pasoooir/mshin-player-data",
    token: "test-token-that-is-long-enough-for-validation",
    fetchImpl: async url => {
      calls.push(String(url));
      return Response.json({ message: "Not Found" }, { status: 404 });
    }
  });
  assert.equal(await store.readJson("players/100099.json"), null);
  assert.equal(calls.length, 1);
  assert.match(calls[0], /contents\/players\/100099\.json/);
});

test("does not treat a missing Git blob as a missing player profile", async () => {
  const calls = [];
  const store = new GitHubJsonStore({
    repository: "pasoooir/mshin-player-data",
    token: "test-token-that-is-long-enough-for-validation",
    fetchImpl: async url => {
      calls.push(String(url));
      if (String(url).includes("/contents/players/100099.json")) {
        return Response.json({ type: "file", sha: "missing-blob-sha", encoding: "none", content: "" });
      }
      return Response.json({ message: "Not Found" }, { status: 404 });
    }
  });
  await assert.rejects(store.readJson("players/100099.json"), error => {
    assert.equal(error.status, 404);
    assert.equal(error.message, "github_storage_404");
    return true;
  });
  assert.equal(calls.length, 2);
});
