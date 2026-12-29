import { GitHubJsonStore } from "./github-json-store.js";
import { handleMarketRequest } from "../../server/src/market.mjs";

const MAX_BODY_BYTES = 4 * 1024 * 1024;
function hasEmail(value) {
  if (Array.isArray(value)) return value.some(hasEmail);
  if (!value || typeof value !== "object") return false;
  return Object.entries(value).some(([key, child]) =>
    /^(email|email_address|google_email)$/i.test(key) || hasEmail(child)
  );
}
function jsonResponse(status, body, headers = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "x-content-type-options": "nosniff", ...headers }
  });
}
async function readBody(request) {
  const reader = request.body?.getReader();
  const chunks = [];
  let size = 0;
  if (reader) {
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > MAX_BODY_BYTES) {
          await reader.cancel().catch(() => {});
          throw Object.assign(new Error("payload_too_large"), { status: 413 });
        }
        chunks.push(value);
      }
    } finally {
      reader.releaseLock();
    }
  }
  if (size === 0) return {};
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  let text;
  try {
    text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    throw Object.assign(new Error("invalid_json"), { status: 400 });
  }
  try {
    const value = JSON.parse(text);
    if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error();
    return value;
  } catch {
    throw Object.assign(new Error("invalid_json"), { status: 400 });
  }
}
function profileDefault(playerId) {
  return { schema_version: 1, user_id: playerId, revision: 0, created_at: null, updated_at: null, market_account: null, game_state: null, city_name: "" };
}

function normalizeCityName(value) {
  if (typeof value !== "string") return null;
  const name = value.normalize("NFC").trim().replace(/\s+/gu, " ");
  const length = Array.from(name).length;
  if (length < 1 || length > 15) return null;
  return { name, key: name.toLocaleLowerCase("en-US") };
}

function invalidProfile() {
  return Object.assign(new Error("profile_invalid"), { status: 500 });
}

function validateStoredProfile(profile, playerId) {
  if (!profile || typeof profile !== "object" || Array.isArray(profile) ||
      profile.schema_version !== 1 ||
      profile.user_id !== playerId ||
      !Number.isSafeInteger(profile.revision) || profile.revision < 0 ||
      (profile.city_name !== undefined && typeof profile.city_name !== "string") ||
      (profile.created_at !== null && typeof profile.created_at !== "string") ||
      (profile.updated_at !== null && typeof profile.updated_at !== "string") ||
      (profile.market_account !== null &&
        (typeof profile.market_account !== "object" || Array.isArray(profile.market_account))) ||
      (profile.game_state !== null &&
        (typeof profile.game_state !== "object" || Array.isArray(profile.game_state))) ||
      hasEmail(profile)) {
    throw invalidProfile();
  }
  return profile;
}

export class MshinApiCoordinator {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.tail = Promise.resolve();
    this.store = null;
    this.ready = null;
  }
  async locked(operation) {
    const previous = this.tail;
    let release;
    this.tail = new Promise(resolve => { release = resolve; });
    await previous;
    try { return await operation(); } finally { release(); }
  }
  async getStore() {
    if (!this.store) {
      this.store = new GitHubJsonStore({
        repository: this.env.GITHUB_JSON_REPOSITORY,
        branch: this.env.GITHUB_JSON_BRANCH || "main",
        token: this.env.GITHUB_JSON_TOKEN
      });
    }
    if (!this.ready) this.ready = this.store.verifyPrivateRepository().catch(error => {
      this.ready = null;
      console.error("[Mshin storage] private repository verification failed", {
        code: String(error?.message || "unknown_storage_error").slice(0, 120),
        status: Number.isInteger(error?.status) ? error.status : null,
        github_message: String(error?.githubMessage || "").slice(0, 180)
      });
      throw error;
    });
    await this.ready;
    return this.store;
  }
  async fetch(request) {
    return this.locked(async () => {
      const url = new URL(request.url);
      const playerId = Number(request.headers.get("x-mshin-player-id"));
      if (!Number.isSafeInteger(playerId) || playerId < 1) return jsonResponse(401, { error: "unauthorized" });
      let storage;
      try { storage = await this.getStore(); }
      catch (error) { return jsonResponse(503, { error: error.message || "json_storage_unavailable" }); }

      const readProfile = async id => {
        const profile = await storage.readJson("players/" + id + ".json");
        if (profile === null) return profileDefault(id);
        return validateStoredProfile(profile, id);
      };
      const writeProfile = async (id, profile) => storage.writeMany([{ path: "players/" + id + ".json", value: profile }]);

      if (request.method === "GET" && url.pathname === "/healthz") {
        return jsonResponse(200, { ok: true, service: "mshin-cloudflare-json-api", storage: "github-private-json" });
      }

      if (request.method === "POST" && url.pathname === "/v1/city/name") {
        try {
          const body = await readBody(request);
          const normalized = normalizeCityName(body.city_name);
          if (!normalized) return jsonResponse(400, {
            error: "invalid_city_name",
            message: "City name must contain 1–15 characters."
          });
          const current = await readProfile(playerId);
          const currentName = typeof current.city_name === "string" ? current.city_name : "";
          const previousNormalized = currentName ? normalizeCityName(currentName) : null;
          if (previousNormalized && previousNormalized.key === normalized.key) {
            return jsonResponse(200, { ok: true, city_name: currentName, revision: current.revision });
          }
          const indexPath = "city-names/index.json";
          const index = await storage.readJson(indexPath) || { schema_version: 1, names: {} };
          if (index.schema_version !== 1 || !index.names || typeof index.names !== "object" || Array.isArray(index.names)) {
            throw new Error("city_name_index_invalid");
          }
          const owner = index.names[normalized.key];
          if (owner && Number(owner.player_id) !== playerId) {
            return jsonResponse(409, { error: "city_name_taken" });
          }
          const now = new Date().toISOString();
          // A rename releases only this player's previous reservation. Names
          // owned by other player IDs remain protected by the shared index.
          if (previousNormalized && previousNormalized.key !== normalized.key) {
            const previousOwner = index.names[previousNormalized.key];
            if (previousOwner && Number(previousOwner.player_id) === playerId) {
              delete index.names[previousNormalized.key];
            }
          }
          index.names[normalized.key] = {
            player_id: playerId,
            city_name: normalized.name,
            created_at: owner?.created_at || now
          };
          const gameState = current.game_state && typeof current.game_state === "object"
            ? structuredClone(current.game_state)
            : {};
          const game = gameState.game && typeof gameState.game === "object"
            ? structuredClone(gameState.game)
            : {};
          game.city_name = normalized.name;
          gameState.game = game;
          const nextProfile = {
            ...current,
            city_name: normalized.name,
            game_state: gameState,
            revision: current.revision + 1,
            created_at: current.created_at || now,
            updated_at: now
          };
          await storage.writeMany([
            { path: "players/" + playerId + ".json", value: nextProfile },
            { path: indexPath, value: index }
          ]);
          return jsonResponse(200, { ok: true, city_name: normalized.name, revision: nextProfile.revision });
        } catch (error) {
          return jsonResponse(error.status || 500, { error: error.status ? error.message : "city_name_registration_failed" });
        }
      }

      if (url.pathname === "/v1/rewards/claim" && request.method === "POST") {
        try {
          const current = await readProfile(playerId);
          const now = new Date();
          const todayUtc = now.toISOString().slice(0, 10);
          const rewardLedgerPath = "rewards/claims.json";
          const rewardLedger = await storage.readJson(rewardLedgerPath) || { schema_version: 1, players: {} };
          rewardLedger.players ||= {};
          const ledgerEntry = rewardLedger.players[String(playerId)] || {};
          const isNewAccount = !current.market_account || typeof current.market_account !== "object";
          const account = isNewAccount
            ? { simoleons: 0, sim_cash: 0, rewards: {} }
            : structuredClone(current.market_account);
          account.simoleons = Number.isSafeInteger(account.simoleons) && account.simoleons >= 0 ? account.simoleons : 0;
          account.sim_cash = Number.isSafeInteger(account.sim_cash) && account.sim_cash >= 0
            ? account.sim_cash
            : Math.max(0, Number(current.game_state?.economy?.sim_cash) || 0);
          account.rewards = account.rewards && typeof account.rewards === "object" ? account.rewards : {};
          const welcomeEligible = isNewAccount || account.rewards.welcome_eligible === true;
          const welcomeGranted = !ledgerEntry.welcome_claimed_at && !account.rewards.welcome_claimed_at && welcomeEligible;
          const dailyGranted = (ledgerEntry.daily_last_claim_utc || account.rewards.daily_last_claim_utc) !== todayUtc;
          const welcome = welcomeGranted ? { simoleons: 5000, sim_cash: 10 } : { simoleons: 0, sim_cash: 0 };
          const daily = dailyGranted ? { simoleons: 100, sim_cash: 0 } : { simoleons: 0, sim_cash: 0 };
          account.simoleons += welcome.simoleons + daily.simoleons;
          account.sim_cash += welcome.sim_cash + daily.sim_cash;
          if (welcomeGranted) account.rewards.welcome_claimed_at = now.toISOString();
          if (welcomeGranted || account.rewards.welcome_eligible === true) delete account.rewards.welcome_eligible;
          if (dailyGranted) account.rewards.daily_last_claim_utc = todayUtc;
          ledgerEntry.welcome_claimed_at ||= account.rewards.welcome_claimed_at || null;
          if (dailyGranted) ledgerEntry.daily_last_claim_utc = todayUtc;
          rewardLedger.players[String(playerId)] = ledgerEntry;
          const gameState = current.game_state && typeof current.game_state === "object"
            ? structuredClone(current.game_state)
            : { economy: {}, storage: { capacity: 30, items: {} } };
          gameState.economy ??= {};
          gameState.economy.simoleons = account.simoleons;
          gameState.economy.sim_cash = account.sim_cash;
          const changed = welcomeGranted || dailyGranted || isNewAccount;
          const next = {
            schema_version: 1, user_id: playerId, revision: current.revision + (changed ? 1 : 0),
            created_at: current.created_at || now.toISOString(), updated_at: changed ? now.toISOString() : current.updated_at,
            market_account: account, game_state: gameState, city_name: current.city_name || ""
          };
          if (changed) {
            await storage.writeMany([
              { path: "players/" + playerId + ".json", value: next },
              { path: rewardLedgerPath, value: rewardLedger }
            ]);
          }
          return jsonResponse(200, {
            ok: true, welcome: { granted: welcomeGranted, ...welcome },
            daily: { granted: dailyGranted, ...daily },
            balances: { simoleons: account.simoleons, sim_cash: account.sim_cash },
            revision: next.revision, game_state: gameState, claimed_day_utc: todayUtc
          });
        } catch {
          return jsonResponse(500, { error: "reward_claim_failed" });
        }
      }

      if (url.pathname === "/v1/profile" && (request.method === "GET" || request.method === "PUT")) {
        if (request.method === "GET") {
          try {
            const profilePath = "players/" + playerId + ".json";
            const storedProfile = await storage.readJson(profilePath);
            if (storedProfile === null) {
              // A successful first authenticated profile read must create the
              // player's private JSON file, even if the app closes before its
              // first gameplay save or reward claim.
              const initializedAt = new Date().toISOString();
              const initialProfile = {
                ...profileDefault(playerId),
                created_at: initializedAt,
                updated_at: initializedAt
              };
              await writeProfile(playerId, initialProfile);
              return jsonResponse(200, initialProfile, { etag: '"0"' });
            }
            const profile = await readProfile(playerId);
            return jsonResponse(200, profile, { etag: '"' + profile.revision + '"' });
          } catch (error) {
            return jsonResponse(error.status || 500, {
              error: error.status ? error.message : "profile_read_failed"
            });
          }
        }
        try {
          const body = await readBody(request);
          if (!Number.isSafeInteger(body.expected_revision) || body.expected_revision < 0) return jsonResponse(400, { error: "expected_revision_required" });
          if (!body.game_state || typeof body.game_state !== "object" || Array.isArray(body.game_state)) return jsonResponse(400, { error: "game_state_must_be_object" });
          if (hasEmail(body.game_state)) return jsonResponse(400, { error: "email_fields_are_forbidden" });
          const current = await readProfile(playerId);
          if (body.expected_revision !== current.revision) return jsonResponse(409, { error: "revision_conflict", revision: current.revision });
          const now = new Date().toISOString();
          const gameState = structuredClone(body.game_state);
          let marketAccount = current.market_account;
          if (marketAccount && typeof marketAccount === "object") {
            gameState.economy ??= {};
            gameState.economy.simoleons = marketAccount.simoleons;
            marketAccount.sim_cash = Number.isSafeInteger(marketAccount.sim_cash) && marketAccount.sim_cash >= 0
              ? marketAccount.sim_cash : Math.max(0, Number(gameState.economy.sim_cash) || 0);
            gameState.economy.sim_cash = marketAccount.sim_cash;
          } else {
            const initial = Number(gameState.economy?.simoleons);
            const initialCash = Number(gameState.economy?.sim_cash);
            marketAccount = {
              simoleons: Number.isSafeInteger(initial) && initial >= 0 ? initial : 0,
              sim_cash: Number.isSafeInteger(initialCash) && initialCash >= 0 ? initialCash : 0,
              rewards: { welcome_eligible: true }
            };
          }
          const next = {
            schema_version: 1, user_id: playerId, revision: current.revision + 1,
            created_at: current.created_at || now, updated_at: now,
            market_account: marketAccount, game_state: gameState, city_name: current.city_name || ""
          };
          await writeProfile(playerId, next);
          return jsonResponse(200, next, { etag: '"' + next.revision + '"' });
        } catch (error) {
          return jsonResponse(error.status || 500, { error: error.status ? error.message : "profile_write_failed" });
        }
      }

      if (url.pathname === "/v1/market" || url.pathname.startsWith("/v1/market/")) {
        let status = 200;
        let payload = {};
        const responseShim = {
          writeHead(code, headers = {}) { status = code; this.headers = headers; },
          end(body) { payload = body ? JSON.parse(body) : {}; }
        };
        const requestShim = { method: request.method };
        await handleMarketRequest({
          request: requestShim,
          response: responseShim,
          url,
          session: { playerId },
          storage,
          readProfile,
          writeProfile,
          withPlayerLock: async (_id, operation) => operation(),
          readJsonBody: () => readBody(request),
          send: (res, code, body) => { res.writeHead(code); res.end(JSON.stringify(body)); }
        });
        return jsonResponse(status, payload);
      }
      return jsonResponse(404, { error: "not_found" });
    });
  }
}
