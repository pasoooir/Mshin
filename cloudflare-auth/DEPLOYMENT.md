# Mshin Cloudflare API deployment

The game remains hosted on GitHub Pages. Cloudflare Workers now runs the authenticated profile and player-market API; the private GitHub repository remains the only store for player and market JSON. D1 stores a SHA-256 hash of Google's stable subject mapped to a numeric player ID, short-lived hashes of one-time login nonces, and hashes of rotating refresh-session secrets. It never stores Google email addresses or raw refresh secrets.

## Provisioned resources

- Worker name: `mshin-player-auth`
- D1 database: `mshin-player-identities`
- D1 location: EU jurisdiction (created in EEUR)
- D1 schema: `player_identities(player_id, google_subject_hash, created_at)`, one-time `auth_nonces(nonce_hash, expires_at)`, and `refresh_sessions(token_hash, player_id, expires_at, created_at)`
- Worker URL: `https://mshin-player-auth.pasoooir-erp.workers.dev`
- Initial D1 sequence is set to `100000`; first and second distinct Google identities receive player IDs `100001` and `100002` respectively.
- JSON repository: `pasoooir/mshin-player-data` (private, branch `main`)
- Durable Object: `MshinApiCoordinator`, one global instance serializing all profile and market writes

The D1 database and schema have already been created in the connected Cloudflare account. The database UUID is recorded in `wrangler.toml`.

## Required secrets and public configuration

From `cloudflare-auth/`, set the secrets using Wrangler (or the Worker Settings > Variables and Secrets dashboard):

```sh
npx wrangler secret put AUTH_TOKEN_SECRET
npx wrangler secret put GITHUB_JSON_TOKEN
```

- `AUTH_TOKEN_SECRET`: a new random secret of at least 32 characters. Keep it only as a Worker secret.
- `GITHUB_JSON_TOKEN`: the existing Fine-grained token, restricted to `pasoooir/mshin-player-data`, with Contents read/write. Never put it in GitHub Pages, Godot, source files, or chat.
- `GOOGLE_CLIENT_ID`: the public Google Web OAuth Client ID. It is already configured in `wrangler.toml` and must remain identical to `mshin/account/google_client_id` in `godot-city-buildit/project.godot`; it is not a secret.
- Keep `GAME_ORIGIN=https://pasoooir.github.io`.

Deploy:

```sh
npm install
npm test
# Apply the additive D1 refresh-session migration before deploying the Worker.
npx wrangler d1 migrations apply mshin-player-identities --remote
npx wrangler deploy
```

## API endpoints

- `GET /healthz` — Worker process health.
- `GET /v1/auth/nonce` — issues a cryptographically random, single-use five-minute nonce stored only as a SHA-256 hash in D1.
- `POST /v1/auth/google` — validates Google ID token, nonce, issuer, audience, signature and expiry; consumes the nonce exactly once; maps the SHA-256 Google subject hash to a numeric player ID in D1; returns a short-lived Mshin bearer token and sets a rotating `HttpOnly; Secure; SameSite=None; Partitioned` refresh cookie.
- `POST /v1/auth/refresh` — rotates the hashed refresh session and returns a fresh 24-hour bearer token. The cookie uses a 365-day sliding inactivity window, renewed on each successful restore; it is not an immortal credential.
- `POST /v1/auth/logout` — revokes the current refresh session and expires the cookie.
- `GET /v1/profile` and `PUT /v1/profile` — read/write only the authenticated player's JSON.
- `GET /v1/market` and `GET /v1/market/mine` — list active offers and the current player's offers.
- `POST /v1/market/list` — reserve seller inventory and create an offer.
- `POST /v1/market/:listing_id/buy` — transfer goods and Simoleons once.
- `POST /v1/market/:listing_id/cancel` — cancel an active offer and release reserved inventory.

The browser launcher sends auth and refresh requests with `credentials: include`; the cookie is host-only, HttpOnly, Secure, partitioned for the GitHub Pages top-level site, and never exposed to Godot JavaScript. The refresh secret is stored only as a SHA-256 hash in D1 and rotated atomically on every use. A 365-day inactivity expiry slides forward after each successful refresh; browser cookie policies, explicit logout, or clearing site data can still end the session. If the browser does not support partitioned cookies or blocks them, Google sign-in remains the fallback. The API derives the player ID from a verified bearer token. It never accepts a client-supplied player ID for data selection. Player profiles reject email fields recursively. The GitHub token stays server-side in Worker Secrets. The Godot web build now has a Google sign-in panel and obtains a one-time nonce before opening Google Identity Services; the Google Web Client ID must be the same in `wrangler.toml` and `godot-city-buildit/project.godot` (`mshin/account/google_client_id`). The game API/Auth URLs are preconfigured to the Worker URL above.

## Consistency and operating limits

Every profile and market API request is routed through one SQLite-backed Durable Object. It serializes operations globally before touching the GitHub branch, avoiding concurrent branch-ref writes from independent Worker isolates. The market transaction writes buyer profile, seller profile and listings into one Git tree/commit. This is suitable for the initial two-account acceptance test, not a high-volume economy.

GitHub is versioned JSON storage, not a transactional database. Each write creates Git objects and a commit, and reads/writes consume GitHub API quota. Cloudflare Workers Free currently includes 100,000 requests/day and 50 external subrequests per invocation; Durable Objects are available on Free with separate daily request/compute quotas. Measure actual usage before expanding the market to many players. Sources: [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) and [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/).

## Current readiness (2026-12-19; live Cloudflare deployment and resource inspection)

- Worker `mshin-player-auth` is deployed at `https://mshin-player-auth.pasoooir-erp.workers.dev`; the live script is present in the connected Cloudflare account.
- The Worker was redeployed on 2026-12-19 from `main` after PR #1192 (stored-profile validation) and PR #1193 (precise missing-file classification). Cloudflare deployment ID: `edd43f94-f54a-4fb9-86e4-c68a620c0443`; version ID: `6affc4fe-0305-4930-a503-158026d00791`; entry point: `cloudflare-auth/src/worker.js`.
- The deployment retained both existing `secret_text` bindings without reading or exposing their values and preserved the D1 and Durable Object bindings. Live settings were re-read after upload: `IDENTITIES`, `API_COORDINATOR`, `AUTH_TOKEN_SECRET`, `GITHUB_JSON_TOKEN`, `GOOGLE_CLIENT_ID`, `GAME_ORIGIN`, `GITHUB_JSON_REPOSITORY` and `GITHUB_JSON_BRANCH` are present.
- The live public `GOOGLE_CLIENT_ID` equals `mshin/account/google_client_id` in `godot-city-buildit/project.godot`; `GAME_ORIGIN` is `https://pasoooir.github.io`. Secret values were not read or exposed.
- The private repository `pasoooir/mshin-player-data` was rechecked and remains private on branch `main`. Its current `players/` directory contains JSON files for IDs 100001 and 100002. Both are valid schema-version-1 revision-zero profiles with `game_state: null`; neither contains email fields. This confirms profile-file provisioning, not a completed real-user city-save round trip.
- A missing player JSON path from the GitHub Contents API is treated as a new profile. A missing referenced Git blob, malformed JSON, permission failure or other storage error is propagated as a storage failure and cannot silently become a new profile. Stored profiles are validated for schema, owner, revision, timestamps, object shape and absence of email fields before they can be returned or overwritten.
- The deployed smoke workflow checks Worker health, CORS, D1-backed nonce issuance, malformed Google-token rejection, unauthorized profile access and rejection of untrusted origins. The Cloudflare Worker unit tests also exercise a complete signed OIDC test-token path with an ephemeral RSA key, including JWKS verification, nonce replay rejection, identity allocation and bearer-session routing. These tests do not substitute for signing in with a real Google account.
- Godot account saves remain scoped to `user://players/<player_id>/`; authenticated snapshots sync to the private GitHub JSON profile. The Web Google adapter is implemented. Native Android Google sign-in is still not implemented by the current adapter and must not be inferred from Android export success.

### Acceptance still required before calling Google sign-in and the online market production-ready

1. Open the published game in a real browser, complete Google Identity Services sign-in with an authorized account, and verify the returned Mayor ID and circular profile image in Settings.
2. Save a changed city name and another game setting; reload the game and verify that both the local save and private `players/<player_id>.json` profile restore the same values.
3. Sign in with a second, distinct Google account on a separate browser/device and verify that its player ID, local save and private JSON file are isolated from the first account.
4. Complete a two-account market cycle: list an item from real inventory, buy it from the second account, verify both balances/inventories and ledger entries, then test cancel/retry and duplicate purchase protection.
5. The current Godot Google adapter explicitly supports the Web build. Native Android Google sign-in is not implemented by this adapter; Android APK export success must not be described as proof of native Google authentication.

**Credential handling:** Google Identity Services on the Web uses the public Web Client ID and the signed ID token. The Google Client Secret is not needed in the Godot client or this Web token-validation flow; keep it private and never commit it. The Worker validates the token using Google's public JWKS and issues its own Mshin session.

The old Node API remains in `server/` for local tests/reference; it is no longer the intended production host.
