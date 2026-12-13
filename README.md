# HuzekuMessage

Кроссплатформенный мессенджер для Android и Windows с чатом поверх других
приложений, плавающим окном Android и будущей демонстрацией экрана.

## Архитектура

```text
HuzekuMessages/
├── app/                 # Flutter-клиент Android/Windows
├── server/              # Node.js REST/WSS server
├── native/android/      # Reserved for Android Overlay/MediaProjection bridges
├── native/windows/      # Reserved for Windows screen-capture integration
├── .github/workflows/   # CI and release builds
├── docker-compose.yml   # Local PostgreSQL
└── docs/                # Architecture and platform notes
```

Стек проекта:

- **Flutter**: shared UI and business logic for Android and Windows.
- **Node.js + Fastify**: REST API, WebSocket transport and signaling.
- **PostgreSQL**: accounts, rooms, memberships and message history.
- **Object storage**: production photo storage; local disk is the development adapter.
- **WebRTC**: later implementation for screen sharing.
- **Argon2id**: password hashing.

## Локальная разработка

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

Для локальной разработки укажи адрес API:

```bash
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:8080
```

Запусти сервер:

```bash
cp .env.example .env
cd server
npm install
npm run migrate
npm run dev
```

Сервер запускается на `http://localhost:8080`, readiness endpoint: `/health`.

При запуске Android-эмулятора вместо `localhost` используй `http://10.0.2.2:8080`.
В релизном приложении можно ввести URL сервера на экране входа; для Android production
используй HTTPS. В Actions можно задать переменную репозитория
`HUZEKU_API_BASE_URL`, а также переопределить её через `workflow_dispatch`.
Без настроенного URL клиент не подменяет сервер фиктивными данными и не сможет
выполнить вход.

## Сборки в GitHub Actions

Workflows `Android APK` и `Windows EXE` запускаются при изменениях в `main` и вручную
через Actions → workflow → Run workflow. Они генерируют платформенный проект Flutter,
собирают Release и публикуют скачиваемые Actions artifacts на 30 дней:

- Android: `HuzekuMessage-Android-APK` (`app-release.apk`).
- Windows: `HuzekuMessage-Windows` (`HuzekuMessage-Portable.zip` и
  `HuzekuMessage-Setup.exe`).

Portable ZIP содержит EXE вместе с нужными DLL и ресурсами Flutter: один EXE отдельно
не является переносимой сборкой. APK можно устанавливать напрямую; публикация в магазине
и стабильные обновления требуют постоянного release keystore, настроенного через
GitHub Secrets. Installer пока не подписывается сертификатом издателя.

Работают регистрация/вход через настоящий HTTP API и сохранение сессии. Сервер должен быть
развёрнут и доступен клиенту. Комнаты, список чатов, обмен сообщениями в UI, фотографии,
Android Overlay/MediaProjection и Windows/WebRTC screen sharing ещё не реализованы;
они не имитируются в приложении.

## Следующие этапы

1. Развёртывание production API и хранилища файлов.
2. Профили, комнаты, участники и чат в клиенте.
3. Фотографии и восстановление realtime-соединения.
4. Android Overlay и MediaProjection.
5. WebRTC и захват экрана Windows.
6. Release keystore, подписание Windows и публикация в GitHub Releases.