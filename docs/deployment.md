# Production deployment

This repository includes a Render Blueprint for the Node.js API and a managed PostgreSQL
database. Render provisions a public HTTPS endpoint and terminates TLS at its edge; WebSocket
upgrade requests at `/ws/rooms/:roomId` use the same host and are upgraded to WSS by the
platform. No URL is hard-coded into the app because the real service URL only exists after
the owner creates the Render service.

## What you need

- A Render account with a payment method for an always-on API and persistent PostgreSQL.
- Write access to `chughuka-sudo/HuzekuMessages`.
- GitHub Actions enabled in the repository.

Render's plans/prices change. Review the current plan and database pricing in Render before
confirming Blueprint creation. Do not select an ephemeral/free database for user accounts.

## Create the backend

1. Sign in to Render and choose **New → Blueprint**.
2. Connect the GitHub account and select `chughuka-sudo/HuzekuMessages`.
3. Select branch `main`; Render detects the repository-root `render.yaml`.
4. Review the proposed resources: `huzeku-api` web service and `huzeku-postgres` database.
5. Choose the same region for both resources and confirm provisioning.
6. Wait for the API deployment to become **Live**. The container runs the idempotent
   PostgreSQL schema migration before starting Fastify.
7. Copy the actual public URL shown for `huzeku-api` (for example, the URL Render assigned
   in its dashboard; do not copy this example as a real address).
8. Test it in a browser or terminal:

   ```sh
   curl --fail https://<actual-render-host>/health
   ```

   A ready service returns `200` with `{"status":"ok"}`. The health check executes a
   database query, so an unavailable database returns `503`.

Render generates the JWT secret and wires the database connection from its private network.
Keep both values in Render's environment settings; do not copy them into the repository.
Render automatically provisions and renews HTTPS certificates for its public hostname.
Clients connect to the API over HTTPS; the equivalent WebSocket URL is WSS on that host.

## Configure client builds

1. In GitHub, open **Settings → Secrets and variables → Actions → Variables**.
2. Add repository variable `HUZEKU_API_BASE_URL` with the exact deployed HTTPS origin,
   without a trailing slash, e.g. `https://<actual-render-host>`.
3. Run **Actions → Android APK → Run workflow** and **Actions → Windows EXE → Run workflow**,
   or push a change to `main`.
4. The value is compiled into both clients. Users then see a collapsed Server settings
   section instead of having to enter the URL; it remains available to change the endpoint.
5. Release APK publishing requires this variable, an `https://` URL, and a live
   `/health` endpoint returning `{"status":"ok"}` (including a healthy database). Create
   and push a version tag after the backend is live:

   ```sh
   git tag v0.1.1
   git push origin v0.1.1
   ```

   The workflow uploads `HuzekuMessages.apk` directly as a GitHub Release asset. It is not
   placed inside a ZIP. The Actions testing artifact is also produced; GitHub wraps Actions
   artifacts in a downloadable ZIP by design.

Manual workflow runs may supply `api_base_url` to test a different server. If no server URL
has been configured, the app does not silently use localhost or a fake server; Server
settings remains expanded and offers a connection check.

## Verify the deployed API

After `/health` is ready, run through a real account and room flow against the deployed URL.
The existing server integration test exercises registration, room creation, message send
and message history against PostgreSQL. For a production smoke check, register a temporary
account from the Android/Windows app, create a room, send a message through the API client,
and then remove the test account/room using an administrative database procedure. Do not
put real user passwords into logs or shell history.

The current UI implements registration, sign-in, session restore, sign-out and server
connectivity checks. Room/chat APIs exist on the backend, but room creation/joining and
message exchange are not yet wired into the Flutter UI. Photos, Android Overlay,
MediaProjection, and screen sharing remain future work; publishing the service does not
make those unfinished client features available.

## Operations and limitations

- Configure Render alerts/backups and verify PostgreSQL restore procedures before inviting
  users. Render PostgreSQL backups and retention depend on the selected database plan.
- API and database are separate managed resources; the APK/EXE does not contain the backend.
- A default Render hostname requires no custom domain. If a custom domain is later added,
  use Render's domain/DNS instructions and wait for certificate issuance before changing
  `HUZEKU_API_BASE_URL`.
- WebSockets are supported by Render's proxy, but the Flutter client does not yet implement
  the room WebSocket connection.
- Release builds are not signed with a durable Android keystore until the repository owner
  configures signing secrets. The current CI APK can be installed for testing, but should
  not be treated as a Play Store release.
