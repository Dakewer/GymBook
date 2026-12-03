# GymBook

GymBook es una aplicación móvil intuitiva y minimalista orientada a entusiastas del fitness que buscan organizar, planificar y dar seguimiento a sus rutinas de entrenamiento de manera eficiente.

[![Security Pipeline](https://github.com/Dakewer/GymBook/actions/workflows/security.yml/badge.svg)](https://github.com/Dakewer/GymBook/actions/workflows/security.yml)

## Tecnologías

- Flutter (Dart) · Android / iOS
- Firebase Authentication (correo/contraseña y Google)
- Cloud Firestore
- Syncfusion Charts

## Ejecutar la app

```bash
flutter pub get
flutter run
```

## Seguridad

El proyecto final de **Desarrollo Seguro de Software** está documentado en [`docs/`](docs/README.md): requerimientos, arquitectura, modelo de amenazas STRIDE, pruebas, correcciones, pipeline y pentest.

| Qué | Comando |
|-----|---------|
| Pruebas unitarias | `flutter test` |
| SAST (Semgrep) | `semgrep scan --config security/semgrep/gymbook-rules.yml` |
| Pruebas de `firestore.rules` | `cd security/firestore-tests && npm ci && npm test` (Node 22 + Java 21) |
| Desplegar reglas | `firebase deploy --only firestore:rules` |
| Pentest de control de acceso | `python3 security/pentest/idor_check.py` (ver [docs/07](docs/07-pentest.md)) |

### Build de release

La firma de release se lee de `android/key.properties`, que **no** se sube al repositorio. Ver [docs/05, V-09](docs/05-correccion-vulnerabilidades.md#v-09--release-firmado-con-llave-de-debug--alto).
