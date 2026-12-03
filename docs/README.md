# GymBook · Proyecto final de Desarrollo Seguro de Software

Equipo: Jair Aguilar, Alan Alejandro Rodríguez Ávalos, Benjamín Rodríguez Cuevas
Profesor: Mtro. Emilio Alberto Oropeza Zurita

## Mapa de la rúbrica

| # | Criterio | Puntos | Dónde está |
|---|----------|--------|-----------|
| 1 | Código del sistema en GitHub | 1 | Repositorio; estructura en [§ Estructura](#estructura-del-repositorio) |
| 2 | Requerimientos del sistema | 1 | [01-requerimientos.md](01-requerimientos.md), [02-arquitectura.md](02-arquitectura.md) |
| 3 | Modelado de amenazas | 1.5 | [03-modelo-de-amenazas.md](03-modelo-de-amenazas.md) + diagrama original del equipo |
| 4 | Pruebas de seguridad (SAST, DAST…) | 1.5 | [04-pruebas-de-seguridad.md](04-pruebas-de-seguridad.md), [`evidencia/`](evidencia/) |
| 5 | Corrección de vulnerabilidades | 1.5 | [05-correccion-vulnerabilidades.md](05-correccion-vulnerabilidades.md) |
| 6 | Seguridad en el pipeline | 1.5 | [06-pipeline-seguro.md](06-pipeline-seguro.md), [`.github/workflows/security.yml`](../.github/workflows/security.yml) |
| 7 | Presentación final | 2 | — |
| ★ | Pentest | extra | [07-pentest.md](07-pentest.md), [`security/pentest/`](../security/pentest/) |

## Resumen en una página

- **Arquitectura**: Flutter + Firebase Auth + Cloud Firestore. No hay API propia: **`firestore.rules` es la capa de autorización** y por eso es el centro del trabajo de seguridad.
- **Amenazas**: 24 amenazas STRIDE con riesgo P×I; en el código original, dos eran críticas (IDOR y datos abiertos) y nueve altas.
- **Pruebas**: Semgrep con 9 reglas propias encontró **31 hallazgos → 0** después de corregir. 33 pruebas de reglas en el emulador: con reglas abiertas **26 ataques tienen éxito**; con `firestore.rules`, **0**. 16 pruebas unitarias, Gitleaks y OSV-Scanner en verde.
- **Correcciones**: 12 vulnerabilidades (V-01 a V-12), 11 corregidas en código y 1 de configuración en consola.
- **Pipeline**: 7 jobs. Las compuertas de seguridad bloquean el build y el despliegue de reglas.
- **Pentest**: 8 hallazgos (F-01 a F-08) con script reproducible contra el proyecto real.

## Estructura del repositorio

```
GymBook/
├── lib/
│   ├── screens/            UI
│   ├── services/           Toda la comunicación con Firebase
│   ├── utils/              validators.dart · auth_guard.dart · app_log.dart   (nuevo)
│   ├── models/  widgets/  data/
├── test/validators_test.dart                         Pruebas unitarias       (nuevo)
├── firestore.rules                                   Autorización backend    (nuevo)
├── firebase.json
├── android/app/src/main/res/xml/network_security_config.xml                  (nuevo)
├── security/                                                                  (nuevo)
│   ├── semgrep/gymbook-rules.yml                     Reglas SAST propias
│   ├── firestore-tests/                              Pruebas de reglas (emulador)
│   └── pentest/idor_check.py                         Pentest de control de acceso
├── .github/workflows/security.yml                    Pipeline DevSecOps      (nuevo)
├── .github/dependabot.yml  ·  .gitleaks.toml                                 (nuevo)
└── docs/                                             Esta documentación      (nuevo)
```

## Pendientes antes de presentar

1. ~~Hacer *push* y dejar que corra el pipeline~~ ✅ PR #1: 6/6 jobs en verde.
2. ~~Pegar la salida real de las pruebas de reglas~~ ✅ 7/26 antes, 33/0 después ([04](04-pruebas-de-seguridad.md) §4.5).
3. Tomar captura de las reglas actuales en la consola de Firebase **antes** de desplegar.
4. Correr el pentest antes y después de `firebase deploy --only firestore:rules` y pegar la salida en [07](07-pentest.md) §7.3.
5. Probar la app completa en un celular después del despliegue (login, crear rutina, entrenar, borrar rutina, borrar cuenta).
6. Configurar en consola: *Email enumeration protection*, restricción de API key y App Check (V-05, V-12).
