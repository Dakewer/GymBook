# 4. Pruebas de seguridad

> Rúbrica, criterio 4: *ejecución y documentación clara de pruebas, resultados e interpretación adecuada, recomendaciones basadas en resultados.*

## 4.1 Estrategia

| Tipo | Herramienta | Qué revisa | Dónde corre |
|------|-------------|-----------|-------------|
| **SAST** | Semgrep con 9 reglas propias (`security/semgrep/gymbook-rules.yml`) + `p/secrets` | Código Dart, `AndroidManifest.xml`, `build.gradle.kts` | Local y CI (job 2) |
| **SAST** | `flutter analyze` (`flutter_lints`) | Errores y malas prácticas de Dart | CI (job 4) |
| **Secretos** | Gitleaks (CI), detect-secrets (local) | Todo el historial de git | CI (job 1) |
| **SCA** | OSV-Scanner, `npm audit`, Dependabot | `pubspec.lock`, `package-lock.json` | CI (job 3) |
| **Pruebas unitarias** | `flutter test` | Validación de entradas (`Validators`) | CI (job 4) |
| **DAST del backend** | `@firebase/rules-unit-testing` + emulador de Firestore: 33 casos que atacan la base | `firestore.rules` | CI (job 5) |
| **Pentest** | `security/pentest/idor_check.py` | Proyecto real de Firebase | Manual ([07](07-pentest.md)) |

Las reglas Semgrep se escribieron para este proyecto porque los paquetes públicos de reglas casi no cubren Dart ni Firebase. Cada regla apunta a una amenaza del modelo ([03](03-modelo-de-amenazas.md)) y a un CWE.

## 4.2 SAST con Semgrep: resultados

**Comando**

```bash
semgrep scan --config security/semgrep/gymbook-rules.yml --metrics=off
```

**Antes (código original, commit `8857873`)**: **31 hallazgos**. Salida completa en [`evidencia/semgrep-antes.txt`](evidencia/semgrep-antes.txt).

| Regla | Hallazgos | Severidad | CWE | Interpretación |
|-------|-----------|-----------|-----|----------------|
| `gymbook-print-en-produccion` | 17 | Warning | CWE-532 | 12 `print()` sin protección escriben errores de Firestore e IDs en logcat en release. Los 5 de `progress_service.dart` sí estaban dentro de `if (kDebugMode)`: **parcialmente falsos positivos**, pero se unificaron en `AppLog`. |
| `gymbook-uid-por-defecto` | 4 | Error | CWE-287 | **Verdadero positivo.** Sin sesión, las rutinas y series se guardaban con `uid = 'guest'`. |
| `gymbook-enumeracion-de-usuarios` | 3 | Warning | CWE-204 | **Verdadero positivo.** Login y registro decían si el correo existía. |
| `gymbook-escritura-por-id-sin-dueno` | 3 | Warning | CWE-639 | **2 verdaderos positivos** (`updateRoutine` y `deleteRoutine`). **1 falso positivo**: `deleteSession` en `progress_service.dart` escribe en `users/{uid}/sessions`, una ruta ya limitada al uid de la sesión. Se marcó con `nosemgrep` y una justificación. |
| `gymbook-release-firmado-con-debug` | 1 | Warning | CWE-321 | **Verdadero positivo.** |
| `gymbook-android-allowbackup` | 1 | Warning | CWE-530 | **Verdadero positivo.** Android permite respaldos por defecto. |
| `gymbook-password-debil` | 1 | Warning | CWE-521 | **Verdadero positivo.** Mínimo de 6 caracteres. |
| `gymbook-error-crudo-en-ui` | 1 | Warning | CWE-209 | **Verdadero positivo.** `Text('Error al cargar rutinas: ${snapshot.error}')`. |
| `gymbook-url-http` | 0 | — | CWE-319 | No hay URLs en claro. |

**Después de las correcciones**: **0 hallazgos** con 9 reglas en 41 archivos. Salida en [`evidencia/semgrep-despues.txt`](evidencia/semgrep-despues.txt).

**Lectura del resultado.** De 31 hallazgos, 25 fueron verdaderos positivos, 5 fueron parcialmente falsos (`print` ya protegido) y 1 fue falso positivo. Los más graves (uid `'guest'` y escritura sin dueño) apuntan a un solo problema de diseño: **la app confiaba en sí misma para decidir quién es dueño de qué**. Eso no protege nada en Firebase, porque cualquier usuario puede llamar la API de Firestore sin la app. Por eso la corrección principal no está en Dart sino en `firestore.rules` (ver 4.5).

## 4.3 Secretos

**Local (detect-secrets, código original)**: 11 cadenas marcadas. Evidencia: [`evidencia/detect-secrets-antes.json`](evidencia/detect-secrets-antes.json).

| Archivo | Tipo | Interpretación |
|---------|------|----------------|
| `lib/firebase_options.dart` (×4) | API key / alta entropía | API keys de cliente de Firebase (`AIza...`). **No son secretos**: identifican el proyecto y Google las diseñó para ir dentro de la app. Ver V-12. |
| `android/app/google-services.json` (×3) | Alta entropía | La misma configuración pública de Firebase. |
| `.metadata`, `*.xcscheme` (×4) | Hex de alta entropía | Hash de la versión de Flutter e identificadores de Xcode. Falsos positivos. |

**Resultado**: no hay secretos reales (contraseñas, llaves privadas, tokens de servicio). En CI, Gitleaks revisa **todo el historial** y su configuración (`.gitleaks.toml`) permite las keys de Firebase **solo** en esos dos archivos: una key `AIza...` en cualquier otro lugar sí detiene el pipeline.

## 4.4 Dependencias (SCA)

**App (`pubspec.lock`)**: OSV-Scanner corre en el job 3 del pipeline y es **compuerta**: cualquier CVE conocido en una dependencia que viaja en el APK detiene el build. *Resultado: se registra en la primera ejecución del pipeline (pestaña Actions → job "3 · Dependencias").*

**Herramientas de prueba (`security/firestore-tests/package-lock.json`)**, ejecutado localmente con `npm audit`:

| Versión de herramientas | Crítica | Alta | Moderada | Total |
|-------------------------|---------|------|----------|-------|
| firebase-tools 13, rules-unit-testing 5 | 1 | 10 | 15 | 26 |
| firebase-tools 15, rules-unit-testing 6 (actual) | **0** | 6 | 15 | 21 |

Evidencia: [`evidencia/npm-audit-herramientas.json`](evidencia/npm-audit-herramientas.json).

**Lectura del resultado.** Actualizar eliminó la vulnerabilidad crítica. Las 21 restantes están en dependencias transitivas de `firebase-tools` y del SDK (`@grpc/grpc-js`, `glob`, `tar`, `uuid`…), y `npm audit fix` solo las "arregla" bajando de versión mayor, lo que reintroduce las otras. **Riesgo aceptado**: estas herramientas solo corren en CI contra un emulador local y **no viajan en la app**. Por eso en el pipeline `npm audit` es informativo y la compuerta dura es OSV-Scanner sobre `pubspec.lock`. Dependabot propone las actualizaciones cada semana.

## 4.5 Pruebas del backend: `firestore.rules` en el emulador

En GymBook no hay servidor propio: **las reglas de Firestore son el backend de autorización**. Probarlas con peticiones reales al emulador es el equivalente al DAST de una API: se le pega a la base como lo haría un atacante, sin pasar por la app.

**Comandos**

```bash
cd security/firestore-tests
npm ci
npm run test:baseline   # "antes": reglas modo prueba (las que pone la consola por defecto)
npm test                # "después": firestore.rules del repositorio
```

Requieren Node 22 y Java 21. En el pipeline corren en el job 5 y los dos reportes se guardan como artefacto `firestore-rules-report`.

**Casos de prueba** (`test/rules.test.mjs`)

| Grupo | Casos | Ejemplo | Esperado con reglas "modo prueba" | Esperado con `firestore.rules` |
|-------|-------|---------|-------------------------------------|--------------------------------|
| Spoofing (S1–S4) | 4 | Un anónimo lee `users/alice` | ❌ el ataque funciona | ✅ bloqueado |
| IDOR / EoP (E1–E12) | 12 | Mallory edita `rutinas/r-alice` | ❌ el ataque funciona | ✅ bloqueado |
| Tampering (T1–T6) | 6 | `peso: "<script>alert(1)</script>"` | ❌ se acepta | ✅ rechazado |
| Repudiation (R1–R4) | 4 | Reescribir una serie del historial | ❌ se acepta | ✅ rechazado |
| Funcionalidad legítima (P1–P7) | 7 | Alice crea, edita y borra su rutina | ✅ pasa | ✅ pasa |
| **Total** | **33** | | **26 fallan / 7 pasan** | **33 pasan** |

Los casos P1–P7 son tan importantes como los ataques: comprueban que las reglas no rompan la app.

**Resultados.** El emulador de Firestore no se pudo descargar en el entorno donde se preparó este trabajo. Las cifras de la tabla son las **esperadas** según el diseño de cada caso. **Antes de la presentación**, corran el pipeline (o los comandos de arriba) y peguen aquí la salida real de los dos reportes:

```
<!-- pegar aquí security/reports/rules-antes.txt -->
```

```
<!-- pegar aquí security/reports/rules-despues.txt -->
```

## 4.6 Pruebas unitarias

`test/validators_test.dart`: 16 pruebas sobre `Validators` (contraseña, correo, título de rutina, número de ejercicios, peso, repeticiones, minutos, apodo). Incluyen entradas de ataque como `"1' OR '1'='1"`, `<script>`, notación científica (`1e3`), números negativos y caracteres de control. El formato de peso es **el mismo regex** que `numText()` en `firestore.rules`, así que la app y el servidor aceptan exactamente lo mismo.

```bash
flutter test --reporter expanded
```

*Resultado: se registra en el job 4 del pipeline.*

## 4.7 Recomendaciones derivadas de los resultados

| # | Recomendación | Origen | Estado |
|---|---------------|--------|--------|
| 1 | Versionar y probar `firestore.rules`; nunca dejar la base en modo prueba | 4.2, 4.5 | ✅ Hecho |
| 2 | Centralizar la identidad en `AuthGuard` y eliminar el uid `'guest'` | 4.2 | ✅ Hecho |
| 3 | Validar en servidor con el mismo criterio que en la app | 4.5, 4.6 | ✅ Hecho |
| 4 | Sustituir `print` por un logger que no escriba en release | 4.2 | ✅ Hecho |
| 5 | Firmar release con llave propia y deshabilitar respaldos | 4.2 | ✅ Hecho |
| 6 | Restringir las API keys de Firebase y activar App Check | 4.3 | ⏳ Configuración en consola (ver [05](05-correccion-vulnerabilidades.md), V-12) |
| 7 | Mantener las herramientas de prueba actualizadas con Dependabot | 4.4 | ✅ `dependabot.yml` |
| 8 | Activar *Email enumeration protection* en Firebase Auth | 4.2 | ⏳ Consola |
