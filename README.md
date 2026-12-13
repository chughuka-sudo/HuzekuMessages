# HuzekuMessage

Кроссплатформенный мессенджер для Android и Windows с чатом поверх других
приложений, плавающим окном Android и будущей демонстрацией экрана.

## Скачать

- **Android APK:** [Скачать новую HuzekuMessages.apk из Actions](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49116170367/artifacts/16676344434)
  - Откройте артефакт и скачайте архив сборки GitHub Actions.
  - Внутри архива находится устанавливаемый файл `HuzekuMessages.apk`.
- **Windows:** [Скачать Portable и Installer из Actions](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49112553382)

Новая версия убирает поле ввода адреса сервера из интерфейса. Production APK использует
адрес сервера только при наличии конфигурации сборки `API_BASE_URL`; выдуманный адрес
не подставляется. Backend пока не развернут публично, поэтому новая сборка ещё не должна
обещаться как production-сервис для реальной регистрации.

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

Сервер запускается на `http://localhost:8080`, readiness endpoint `/health` также проверяет
доступность PostgreSQL.

Для Android-эмулятора используй `http://10.0.2.2:8080`. Это только локальная разработка.
Production backend ещё не создан: не используй localhost в release APK.
См. [инструкцию развёртывания backend](docs/deployment.md).

## Сборки в GitHub Actions

Workflows `Android APK` и `Windows EXE` запускаются при изменениях в `main` и вручную
через Actions → workflow → Run workflow. Они генерируют платформенный проект Flutter,
собирают Release и публикуют Actions artifacts на 30 дней. Для сборки с production API
задай Actions repository variable `HUZEKU_API_BASE_URL` после развёртывания backend.
Адрес передаётся в приложение через `--dart-define=API_BASE_URL` и пользователь не вводит
его вручную на экране входа.

При push version tag (`v*`) Android workflow собирает `HuzekuMessages.apk` и загружает его
отдельным файлом в GitHub Release. Release требует заданный HTTPS API URL. Например:

```bash
git tag v0.1.1
git push origin v0.1.1
```

GitHub Actions Artifacts скачиваются в ZIP-обёртке платформой GitHub. Для обычной установки
открой GitHub Release и скачай непосредственно `HuzekuMessages.apk`, не artifact ZIP.

### Ранее собранные тестовые артефакты

| Платформа | Содержимое | Размер архива | Проверка сборки |
|---|---|---:|---|
| Android | Release APK внутри артефакта | 23,2 МБ | [Скачать артефакт](https://api.github.com/repos/chughuka-sudo/HuzekuMessages/actions/artifacts/16672969664/zip) |
| Windows | Portable ZIP и Installer EXE внутри артефакта | 21,6 МБ | [Скачать артефакт](https://api.github.com/repos/chughuka-sudo/HuzekuMessages/actions/artifacts/16673872545/zip) |

- Android запуск: [GitHub Actions run #49107779043](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49107779043)
- Windows запуск: [GitHub Actions run #49108060347](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49108060347)
- Android артефакт: [HuzekuMessage-Android-APK](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49107779043/artifacts/16672969664)
- Windows артефакт: [HuzekuMessage-Windows](https://github.com/chughuka-sudo/HuzekuMessages/actions/runs/49108060347/artifacts/16673872545)
- SHA-256 Android артефакта: `7e361a00d5a840f39b9db49d3b1f9c0ec25b244d34d6a915c958573cfb799866`
- SHA-256 Windows артефакта: `a1ef389549e5920b45fd2147c0f9ddeb059c3777d34888d928cbcf2b016b5efb`

Оба запуска завершились с результатом `success`. Это предыдущие тестовые артефакты;
их срок хранения ограничен 30 днями, они не включают несуществующий production endpoint.
Новый release-файл будет опубликован после создания backend, задания
`HUZEKU_API_BASE_URL` и push-тега версии.

### Установка Android

1. Откройте ссылку артефакта в разделе [Скачать](#скачать).
2. Скачайте ZIP-архив Actions и распакуйте его.
3. Передайте на Android-устройство файл `HuzekuMessages.apk`.
4. Разрешите установку приложения из выбранного файлового менеджера, если Android запросит подтверждение.

APK содержит Release-сборку Flutter. Для стабильных обновлений и публикации в Google Play
нужен постоянный release keystore.

### Установка Windows

1. Скачайте артефакт `HuzekuMessage-Windows`.
2. Распакуйте ZIP.
3. Для Portable-запуска откройте папку и запустите `huzeku_message.exe`.
4. Для установки откройте `HuzekuMessage-Setup.exe` и следуйте шагам установщика.

Portable ZIP содержит исполняемый файл вместе с необходимыми DLL и ресурсами Flutter.
Он не требует отдельной установки. Windows Installer создаёт ярлыки и записывает приложение
в список установленных программ.

### Сборка и тестирование

- Android: Flutter project generation, `flutter pub get`, `flutter analyze --no-fatal-infos`,
  `flutter test`, `flutter build apk --release`.
- Windows: Flutter project generation, `flutter pub get`, `flutter analyze --no-fatal-infos`,
  `flutter test`, `flutter build windows --release`, упаковка Inno Setup.
- Для Android настроены Ubuntu runner и Java 17.
- Для Windows настроен Windows runner и установка Inno Setup.

Portable ZIP содержит EXE вместе с нужными DLL и ресурсами Flutter: один EXE отдельно
не является переносимой сборкой. APK можно устанавливать напрямую; публикация в магазине
и стабильные обновления требуют постоянного release keystore, настроенного через
GitHub Secrets. Installer пока не подписывается сертификатом издателя.

Работают регистрация/вход через настоящий HTTP API и сохранение сессии. Render deployment
описан, но требует действий владельца аккаунта и пока не создан; без доступного backend
регистрация недоступна. Бэкенд предоставляет API комнат и сообщений с интеграционными
тестами, но создание/подключение комнат и обмен сообщениями ещё не встроены в Flutter UI.
Фотографии, Android Overlay/MediaProjection и Windows/WebRTC screen sharing не реализованы
и не имитируются.

## Следующие этапы

1. Развёртывание production API и PostgreSQL по [инструкции](docs/deployment.md).
2. Профили, комнаты, участники и чат в клиенте.
3. Фотографии и восстановление realtime-соединения.
4. Android Overlay и MediaProjection.
5. WebRTC и захват экрана Windows.
6. Release keystore, подписание Windows и публикация в GitHub Releases.