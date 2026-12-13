# HuzekuMessage architecture

## Boundaries

- `app/` owns UI state and platform-independent client logic.
- `native/android/` owns Android Overlay and MediaProjection integration.
- `native/windows/` owns Windows capture and release integration.
- `server/` owns authentication, authorization, persistence and real-time delivery.

## Trust model

The server is authoritative for identity, room membership, room capacity and message
history. Clients never decide whether a user is allowed to join or read a room.

Passwords are hashed with Argon2id. JWTs are bearer credentials with a finite lifetime.
The JWT secret and database credentials are supplied only through environment variables.

## Real-time transport

REST endpoints implement account, room and history operations. WebSocket connections
carry room-scoped message events. Clients must recover from disconnects and replay history
through the pagination endpoint before reconnecting.

## Media

WebRTC signaling is a separate server concern. Media forwarding must not use local image
substitution or fake stream objects. Android capture uses MediaProjection and explicit
system consent. Windows capture uses the desktop/window capture APIs of the chosen
packaging stack.
