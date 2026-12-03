# 6. Seguridad en el pipeline CI/CD

> Rúbrica, criterio 6: *integración efectiva de seguridad en CI/CD, documentación y explicación del proceso.*

Archivo: [`.github/workflows/security.yml`](../.github/workflows/security.yml). Corre en cada `push` y `pull request` a `main` y `develop`, a mano (*workflow_dispatch*) y cada lunes, para detectar CVEs nuevos en dependencias que no cambiaron.

## 6.1 Diagrama

```mermaid
flowchart LR
  PR([push / pull request]) --> S1 & S2 & S3 & S4 & S5
  S1[1 · Gitleaks\nsecretos en historial]
  S2[2 · Semgrep\nSAST reglas GymBook]
  S3[3 · OSV-Scanner\nCVEs en pubspec.lock]
  S4[4 · flutter analyze\n+ flutter test]
  S5[5 · Emulador Firestore\n33 ataques a las reglas]
  S1 & S2 & S3 & S4 & S5 --> B[6 · Build APK\nrelease ofuscado]
  B --> D{main?}
  S5 --> D
  D -- sí --> DEP[7 · firebase deploy\n--only firestore:rules]
  D -- no --> FIN([fin])
```

Los jobs 1 a 5 corren en paralelo. El build (6) **solo corre si los cinco pasan**, y el despliegue de reglas (7) solo en `main`. Así ningún APK ni ninguna regla llega a producción sin pasar por las compuertas.

## 6.2 Compuertas

| Job | Herramienta | Falla el pipeline cuando… | Amenaza que cubre | Artefacto |
|-----|-------------|---------------------------|-------------------|-----------|
| 1 · Secretos | Gitleaks (`fetch-depth: 0`) | Hay un secreto en cualquier commit del historial, no solo en el último | I-06 | Comentario / log |
| 2 · SAST | Semgrep: `gymbook-rules.yml` + `p/secrets` | Cualquier hallazgo (`--error`) | S-02, I-02, I-03, I-04, E-01, T-04, S-03 | `semgrep-report` (SARIF + texto) |
| 3 · SCA | OSV-Scanner | Hay un CVE conocido en una dependencia de la app | RS-12 | Log |
| 3 · SCA | `npm audit` | Nunca (informativo; ver [04](04-pruebas-de-seguridad.md) §4.4) | — | Log |
| 4 · Calidad | `flutter analyze --no-fatal-infos`, `flutter test` | Errores o warnings del analizador; una prueba unitaria falla | T-02 | `coverage` |
| 5 · Reglas | Mocha + `@firebase/rules-unit-testing` + emulador | Alguno de los 33 casos falla con `firestore.rules` | I-01, E-01, E-03, T-02, T-03, R-02, R-03, D-02 | `firestore-rules-report` (antes y después) |
| 6 · Build | `flutter build apk --release --obfuscate --split-debug-info` | No compila | T-04 | `gymbook-apk` (7 días) |
| 7 · Deploy | `firebase deploy --only firestore:rules` | No hay credenciales: avisa y no despliega | V-01 | — |

El job 5 corre dos veces las pruebas: primero con las reglas "modo prueba" (`continue-on-error`, se **espera** que fallen) y después con las reglas reales. Los dos reportes quedan como artefacto para la presentación: muestran el antes y el después.

## 6.3 Otras medidas

- **Permisos mínimos del token de GitHub**: `permissions: contents: read` en todo el workflow.
- **Dependabot** (`.github/dependabot.yml`): PR semanales para `pub`, `npm` y las propias GitHub Actions.
- **`concurrency`**: si llega un push nuevo, se cancela la ejecución anterior de la misma rama.
- **Entorno `production`** para el despliegue: en GitHub se puede exigir aprobación manual antes de desplegar reglas.
- **Secretos fuera del código**: la cuenta de servicio va en `secrets.FIREBASE_SERVICE_ACCOUNT`; `key.properties` y `*.jks` están en `.gitignore` y Gitleaks lo vigila.

## 6.4 Cómo activarlo

1. Hacer commit de todo (`.github/`, `security/`, `firestore.rules`, `docs/`) y *push* a GitHub. El workflow aparece en la pestaña **Actions**.
2. **(Opcional, para el job 7)** Crear la cuenta de servicio de despliegue:
   - Google Cloud Console del proyecto `gymbook-a2ed8` → IAM → Service Accounts → crear una con el rol **Firebase Rules Admin** (mínimo privilegio: solo puede publicar reglas). Si el despliegue falla por permisos, agreguen **Service Usage Consumer**.
   - Crear una llave JSON y pegarla en GitHub → Settings → Secrets and variables → Actions → `FIREBASE_SERVICE_ACCOUNT`.
   - Settings → Environments → `production` → *Required reviewers* (opcional).
3. **Protección de rama** (Settings → Branches → `main`): exigir que pasen los checks *1 · Secretos*, *2 · SAST*, *3 · Dependencias*, *4 · Análisis estático Dart*, *5 · Pruebas de firestore.rules* antes de hacer merge. Con eso, el pipeline deja de ser un aviso y se vuelve una compuerta real.

> Si `flutter analyze` marca warnings que ya existían en el código, corríjanlos o, solo para la entrega, cambien a `flutter analyze --no-fatal-warnings` y anótenlo como deuda técnica.

## 6.5 Recomendaciones de endurecimiento

- Fijar cada *action* a un SHA en vez de un tag (`actions/checkout@<sha>`), para que un tag movido no ejecute código ajeno en el pipeline. Dependabot actualiza los SHA.
- Subir el SARIF de Semgrep a *GitHub Code Scanning* (`github/codeql-action/upload-sarif`) si el repositorio es público o tiene GitHub Advanced Security.
- Agregar un escaneo del APK con MobSF como paso posterior al build.
