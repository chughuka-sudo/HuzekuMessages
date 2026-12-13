# HuzekuMessage

Кроссплатформенный мессенджер для Android и Windows с чатом поверх других
приложений, плавающим окном Android и будущей демонстрацией экрана.

## Архитектура

```text
HuzekuMessages/
├── app/                 # Flutter-clients for Android and Windows
├── server/              # Node.js REST/WSS server
├── native/android/      # Reserved for Android Overlay/MediaProjection bridges
├── native/windows/      # Reserved for Windows screen-capture integration
├── .github/workflows/   # CI and release builds
├── docker-compose.yml   # Local PostgreSQL
└── docs/                # Architecture and platform notes
```

The planned runtime stack:

- **Flutter**: shared UI and business logic for Android and Windows.
- **Node.js + Fastify**: REST API, WebSocket transport and signaling.
- **PostgreSQL**: accounts, rooms, memberships and message history.
- **Object storage**: production photo storage; local disk is the development adapter.
- **WebRTC**: later implementation for screen sharing.
- **Argon2id**: password hashing.

## Разработка

Requirements:

- Node.js 20 or newer
- Docker with Docker Compose
- Flutter stable for client builds
- PostgreSQL, when running without Docker

Start PostgreSQL:

```bash
docker compose up -d postgres
```

Запуск клиента после установки Flutter:

```bash
cd app
flutter pub get
flutter run -d windows
# или
flutter run -d android
```

Адрес API задается при сборке:

```bash
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:8080
```

Configure the server:

```bash
cp .env.example .env
cd server
npm install
npm run migrate
npm run dev
```

The server runs on `http://localhost:8080`. `/health` is the readiness endpoint.

For the client, use the repository root environment file for configuration only.
Never commit real credentials or JWT secrets.

## Build artifacts

- Android: signed APK/AAB through a release workflow.
- Windows: portable EXE and installer EXE.
- Release binaries: GitHub Releases.

Android Overlay and MediaProjection, plus Windows screen capture, require platform-specific
native implementations and cannot be represented as a web-only demo.

## Development plan

1. Repository, shared Flutter shell, server and database foundation.
2. Real username/password accounts, profiles and persistent sessions.
3. Rooms, membership limits, room passwords and unique room codes.
4. REST message history, file uploads and WebSocket delivery.
5. Android Overlay and MediaProjection.
6. WebRTC screen sharing and Windows capture.
7. CI, release packaging and security/performance validation.