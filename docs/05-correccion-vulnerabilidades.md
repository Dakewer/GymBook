# 5. Corrección de vulnerabilidades

> Rúbrica, criterio 5: *implementación efectiva de soluciones, documentación del proceso de corrección.*

## 5.1 Proceso

1. **Detección**: Semgrep, detect-secrets y revisión manual del código y de la arquitectura ([04](04-pruebas-de-seguridad.md)).
2. **Clasificación**: cada hallazgo se ligó a una amenaza STRIDE y se le dio riesgo P×I ([03](03-modelo-de-amenazas.md)).
3. **Prueba que reproduce el problema**: antes de corregir, se escribió un caso que lo demuestra (prueba de reglas o regla Semgrep).
4. **Corrección**: primero en el servidor (`firestore.rules`) y después en la app como defensa en profundidad.
5. **Verificación**: la misma prueba ahora pasa y el pipeline la vuelve a correr en cada cambio, para que el problema no regrese.

## 5.2 Resumen

| ID | Vulnerabilidad | CWE | Riesgo | Archivos | Verificación |
|----|----------------|-----|--------|----------|--------------|
| V-01 | Reglas de Firestore fuera del repositorio y sin pruebas | CWE-284 | **Crítico** | `firestore.rules`, `firebase.json` | 33 pruebas de reglas |
| V-02 | IDOR: editar y borrar rutinas ajenas por ID | CWE-639 | **Crítico** | `firestore_service.dart`, `firestore.rules` | E4, E5, E12, Semgrep |
| V-03 | Sin validación de datos en el servidor | CWE-20 | Alto | `firestore.rules`, `validators.dart`, pantallas | T1–T6, unit tests |
| V-04 | uid por defecto `'guest'` | CWE-287 | Medio | `auth_guard.dart`, 3 pantallas | S2, Semgrep |
| V-05 | Enumeración de usuarios | CWE-204 | Medio | `login_screen.dart`, `register_screen.dart` | Semgrep |
| V-06 | Contraseña débil (6 caracteres) y recortada con `trim()` | CWE-521 | Medio | `register_screen.dart`, `login_screen.dart` | Unit tests, Semgrep |
| V-07 | Errores internos mostrados al usuario | CWE-209 | Bajo | `routines_screen.dart`, `profile_screen.dart`, login | Semgrep |
| V-08 | `print()` en producción | CWE-532 | Bajo | `app_log.dart`, 4 archivos | Semgrep |
| V-09 | Release firmado con la llave de debug | CWE-321 | Alto | `build.gradle.kts`, `.gitignore` | Semgrep |
| V-10 | Respaldos permitidos y tráfico en claro no bloqueado | CWE-530, CWE-319 | Medio | `AndroidManifest.xml`, `network_security_config.xml` | Semgrep |
| V-11 | Repudio: fechas del cliente, historial reescribible, borrado sin rastro | CWE-778 | Medio | `firestore_service.dart`, `user_service.dart`, `firestore.rules` | R1–R4, P3, P6 |
| V-12 | API keys de Firebase sin restricción | CWE-1188 | Informativo | Consola de Google Cloud | Manual |

---

## V-01 · Reglas de Firestore fuera del repositorio y sin pruebas · Crítico

**Problema.** El repositorio no tenía `firestore.rules`. Las reglas vivían solo en la consola de Firebase, sin revisión ni pruebas. Cuando se crea la base en "modo prueba", la consola pone:

```
allow read, write: if request.time < timestamp.date(...);
```

Con eso, **cualquier persona con el `projectId` (que va dentro del APK) puede leer, modificar o borrar todos los datos de todos los usuarios**, sin la app y sin cuenta.

Además, la app no revisaba al dueño en ningún lado (V-02), así que **la seguridad de todos los datos dependía de unas reglas que nadie había revisado**. Para saber en qué estado está hoy el proyecto real: abran Firestore → Rules en la consola, tomen captura para la presentación y corran el pentest ([07](07-pentest.md)) antes de desplegar las reglas nuevas.

**Corrección.** Se creó [`firestore.rules`](../firestore.rules) con:

- *Default deny*: solo existen las colecciones declaradas.
- Funciones `ownsExisting()` / `ownsIncoming()` / `isUser(uid)` en cada colección.
- Validación de esquema (V-03), inmutabilidad (V-11).

`firebase.json` ahora apunta a las reglas, así que se despliegan con:

```bash
firebase deploy --only firestore:rules
```

En CI se despliegan solas desde `main` cuando pasan las pruebas (job 7).

## V-02 · IDOR en rutinas · Crítico

**Antes** (`lib/services/firestore_service.dart`):

```dart
Future<void> updateRoutine(String routineId, String title, List<String> exerciseIds) {
  return rutinas.doc(routineId).update({ 'title': title, 'exerciseIds': exerciseIds });
}
Future<void> deleteRoutine(String routineId) {
  return rutinas.doc(routineId).delete();
}
```

Cualquiera que conozca un `routineId` podía modificar o borrar la rutina, sin importar de quién fuera.

**Después**, en el servidor (lo que realmente protege):

```
match /rutinas/{routineId} {
  allow read:   if ownsExisting();
  allow update: if ownsExisting() && uidUnchanged() && validRoutine(request.resource.data) ...;
  allow delete: if ownsExisting();
}
```

Y en la app, como defensa en profundidad y para dar un error limpio:

```dart
Future<bool> updateRoutine(String routineId, String title, List<String> exerciseIds) async {
  final uid = AuthGuard.requireUid();
  _validateRoutine(title, exerciseIds);
  await _assertOwner(routineId, uid);   // lanza NotOwnerException
  ...
}
```

## V-03 · Sin validación en el servidor · Alto

**Problema.** La app no validaba formatos (un peso podía ser cualquier texto), y aunque lo hiciera, se puede saltar llamando la API directo.

**Corrección.** Las mismas reglas en dos lugares:

| Campo | `Validators` (app) | `firestore.rules` (servidor) |
|-------|-------------------|------------------------------|
| Título de rutina | 1–60 caracteres, sin caracteres de control | `title.size() >= 1 && <= 60` |
| Ejercicios por rutina | 1–30 | `exerciseIds.size() >= 1 && <= 30` |
| Peso | `^[0-9]{1,4}(\.[0-9]{1,2})?$`, ≤ 1000 | `numText()`, mismo regex |
| Repeticiones / minutos | entero 1–1000 / 1–1440 | `numText()` |
| Apodo | ≤ 40 | `optStr(d, 'apodo', 40)` |
| Campos permitidos | — | `keys().hasOnly([...])` en cada colección |
| Metas diarias | — | 0–10000 kcal, 0–1440 min |

## V-04 · uid `'guest'` · Medio

**Antes**, en 4 lugares: `final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';`

**Después**: [`lib/utils/auth_guard.dart`](../lib/utils/auth_guard.dart). Los servicios obtienen la identidad con `AuthGuard.requireUid()`, que lanza `NotAuthenticatedException` si no hay sesión. Las pantallas **ya no mandan el uid**: `addRoutine(title, ids)` en lugar de `addRoutine(uid, title, ids)`. Así la identidad nunca viene de un parámetro que se pueda manipular (C02 del diagrama original: *"identidad tomada del JWT verificado, nunca de un identificador enviado por el cliente"*).

## V-05 · Enumeración de usuarios · Medio

**Antes**: `'No existe ningún usuario con este correo.'`, `'Contraseña incorrecta.'`, `'Este correo ya está registrado en la plataforma.'`

**Después**: `'Correo o contraseña incorrectos.'` en login y `'No se pudo crear la cuenta. Si ya tienes una, inicia sesión.'` en registro. Solo se distinguen `too-many-requests` y los errores de red, que no revelan nada de la cuenta.

**Pendiente en consola**: en la configuración de Firebase Authentication, activar **Email enumeration protection**, para que el endpoint de Auth tampoco lo revele.

## V-06 · Contraseña débil · Medio

- Mínimo de 6 → **8 caracteres con letras y números**, máximo 128 (`Validators.password`, NIST SP 800-63B).
- Se quitó `.trim()` de la contraseña en login y registro: un espacio al inicio o al final es parte del secreto, y recortarlo cambia la contraseña sin que el usuario lo sepa.
- **Recomendado en consola**: configurar la *password policy* de Firebase Authentication con los mismos requisitos, para que también se apliquen a cuentas creadas por la API.

## V-07 · Errores internos en pantalla · Bajo

`Text('Error al cargar rutinas: ${snapshot.error}')` mostraba rutas de colecciones y mensajes de reglas. También se mostraban `$e` crudos al fallar Google Sign-In y al guardar la foto. Ahora se muestran mensajes genéricos y el detalle va a `AppLog.e()`.

## V-08 · `print()` en producción · Bajo

[`lib/utils/app_log.dart`](../lib/utils/app_log.dart): `AppLog.d()` y `AppLog.e()` usan `debugPrint` solo si `kDebugMode`. Se reemplazaron los 17 `print()`. `flutter_lints` ya incluye `avoid_print`, así que `flutter analyze` en CI también lo vigila.

## V-09 · Release firmado con llave de debug · Alto

**Antes** (`android/app/build.gradle.kts`): `signingConfig = signingConfigs.getByName("debug")`.

**Después**: se lee `android/key.properties` (en `.gitignore` junto con `*.jks` y `*.keystore`). Si no existe, el APK de release sale **sin firmar**, en lugar de firmarse con una llave pública. Para generar la llave del equipo:

```bash
keytool -genkey -v -keystore ~/gymbook-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias gymbook
```

```properties
# android/key.properties  (NO subir a git)
storePassword=...
keyPassword=...
keyAlias=gymbook
storeFile=/ruta/a/gymbook-release.jks
```

En CI el APK además se compila con `--obfuscate --split-debug-info`.

## V-10 · Respaldos y tráfico en claro · Medio

`AndroidManifest.xml`:

```xml
android:allowBackup="false"
android:fullBackupContent="false"
android:usesCleartextTraffic="false"
android:networkSecurityConfig="@xml/network_security_config"
```

[`network_security_config.xml`](../android/app/src/main/res/xml/network_security_config.xml) bloquea HTTP y **solo confía en las CA del sistema**, así que un proxy MITM con un certificado instalado por el usuario no puede leer el tráfico (T02).

## V-11 · Repudio · Medio

| Antes | Después |
|-------|---------|
| `'fecha': Timestamp.now()` (reloj del celular, se puede adelantar o atrasar) | `FieldValue.serverTimestamp()` y la regla exige `fecha == request.time` |
| El historial de series se podía reescribir | `historial_series`: `allow update: if false` |
| Borrar una rutina la eliminaba para siempre | Borrado lógico: `deleted: true`, `deletedAt`; la app filtra con `isActiveRoutine()` |
| No había registro de acciones | `auditoria`: crear / editar / borrar rutina y borrar cuenta, con uid y hora del servidor; nadie la lee ni la borra desde la app |
| Serie e historial en dos escrituras sueltas (podían quedar inconsistentes) | Un solo `WriteBatch` atómico |

## V-12 · API keys de Firebase sin restricción · Informativo

Las keys `AIza...` de `firebase_options.dart` y `google-services.json` **no son secretos**: Google las diseñó para ir en la app, y lo que protege los datos son las reglas (V-01). Aun así, conviene limitarlas para reducir abuso por bots (T03). Pasos en consola, **no hechos en código**:

1. Google Cloud Console → APIs & Services → Credentials → la key de Android → *Application restrictions*: **Android apps**, con el paquete y la huella SHA-1 de la llave de release.
2. *API restrictions*: solo Firebase Installations, Identity Toolkit, Cloud Firestore, FCM.
3. Firebase → **App Check** con Play Integrity y activar *enforcement* en Firestore y Authentication.

## 5.3 Cambios que no rompen datos existentes

- Las rutinas creadas antes no tienen `deleted` ni `updatedAt`: se leen normal y la primera edición agrega esos campos.
- `progreso_ejercicios` se escribe con `set` sin `merge`, así que los documentos viejos con campos de versiones anteriores (`trackingType`, `duracion`) se reemplazan completos y pasan la validación.
- Al finalizar un entrenamiento, la duración se topa en 1440 minutos para que una sesión con el cronómetro olvidado no la rechacen las reglas.

**Antes de desplegar las reglas** corran la app con el emulador o revisen en la consola (Firestore → Rules → *Rules Playground*) que login, crear rutina, entrenar y borrar cuenta funcionen.
