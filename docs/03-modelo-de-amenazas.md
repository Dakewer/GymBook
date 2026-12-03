# 3. Modelo de amenazas (STRIDE)

> Rúbrica, criterio 3: *identificación precisa de amenazas, análisis detallado y completo, propuestas de mitigación adecuadas.*

Este documento parte del diagrama original del equipo (`Desarrollo_Seguro_DiagramaProyecto.pdf`) y lo ajusta a la arquitectura que realmente se implementó (Flutter + Firebase).

## 3.1 Alcance, activos y actores

**Fronteras de confianza** (igual que en el diagrama original):

1. **Dispositivo del usuario** (no confiable): el celular puede perderse, estar *rooteado* o tener malware. Ahí solo viven la app y el token de sesión, nunca la contraseña.
2. **Backend Firebase** (confiable): Firebase Auth y `firestore.rules`. Es la única puerta hacia los datos.
3. **Base de datos** (la más protegida): Cloud Firestore. Solo se llega a ella a través de las reglas.

| Activo | Descripción | Dónde vive | Valor |
|--------|-------------|------------|-------|
| A01 | Credenciales: contraseña (solo en tránsito), hash en Firebase Auth, ID token y refresh token | Dispositivo / Firebase Auth | Alto |
| A02 | Datos personales: nombre, correo, apodo, foto, metas | `users/{uid}` | Medio |
| A03 | Historial de rutinas, series y progreso | `rutinas`, `historial_series`, `progreso_ejercicios`, `sessions` | Medio |
| A04 | Integridad de la app distribuida (APK firmado) | Tienda / repositorio | Alto |

> Nota: la descripción original mencionaba guardar edad, estatura y peso del usuario. La versión actual del código no guarda esos campos. Si se agregan, entran como A02 y las reglas `validUser()` deben ampliarse con sus límites.

| Actor | Descripción | Capacidad |
|-------|-------------|-----------|
| T01 | Usuario malicioso registrado | Tiene una cuenta válida y su propio ID token. Puede llamar la API REST de Firestore sin pasar por la app (curl, Postman, script). |
| T02 | Atacante *man-in-the-middle* | Controla la red (Wi-Fi pública, proxy con CA instalada). |
| T03 | Atacante externo o bots | Sin cuenta. Conoce el `projectId` y la API key, que van dentro del APK. |

## 3.2 Qué cambió respecto al diagrama original

| Control original | Diseño original | Implementación con Firebase | Estado |
|------------------|-----------------|------------------------------|--------|
| C01 HTTPS/TLS + *certificate pinning* | TLS hacia la API REST | El SDK de Firebase usa TLS 1.2+ hacia `*.googleapis.com`. Se agregó `network_security_config.xml`: sin HTTP en claro y sin CA instaladas por el usuario. | ✅ Implementado. *Pinning*: **no se aplica** a propósito, porque Google rota sus certificados y fijarlos rompería la app. Confiar solo en CA del sistema da una protección equivalente contra T02 con CA instalada. |
| C02 JWT firmado con expiración corta | JWT emitido por la API propia | Firebase emite un ID token JWT RS256 de 1 hora, verificado en cada petición; `request.auth` en las reglas. | ✅ Firebase + reglas |
| C03 bcrypt/Argon2 con sal | Tabla `Usuarios` propia | Firebase Auth guarda las contraseñas con **scrypt modificado** y sal por usuario. El equipo nunca ve las contraseñas. | ✅ Administrado |
| C04 Consultas parametrizadas | SQL | Firestore no usa SQL; las consultas son estructuradas y no existe la inyección SQL. **C04 se reinterpreta** como validación de tipo, formato y tamaño en `firestore.rules` y `Validators`. | ✅ Implementado |
| C05 Propiedad del recurso | Revisión en la API | `resource.data.uid == request.auth.uid` en cada regla, y `_assertOwner()` en la app como defensa en profundidad. | ✅ Implementado |
| Usuario de BD con mínimo privilegio | Usuario SQL dedicado | No hay usuario de BD: la app solo tiene los permisos que dan las reglas, con **todo lo demás negado por defecto**. El Admin SDK no se usa en la app. | ✅ Implementado |
| Rate limiting por IP y por cuenta | En la API | Firebase Auth limita los intentos de login (`too-many-requests`). Para Firestore se recomienda **App Check** (ver §3.5). | ⚠️ Parcial |
| Bitácora de auditoría append-only | Logs del servidor | Colección `auditoria`: solo `create`, con `fecha == request.time`; nadie la lee ni la borra desde la app. | ✅ Implementado |
| Borrado lógico | Tabla `Rutinas` | `deleteRoutine()` marca `deleted: true` + `deletedAt`; el borrado físico solo ocurre al eliminar la cuenta. | ✅ Implementado |
| Cifrado en reposo (A02) | Tabla `Perfil` | Firestore cifra todo en reposo con AES-256 (Google). | ✅ Administrado |
| Catálogo de ejercicios de solo lectura | Permiso de lectura | El catálogo es un *asset* dentro de la app; no existe en la BD, y cualquier escritura a `ejercicios` se rechaza (regla por defecto). | ✅ |
| Módulo de cálculo de progreso interno | Servicio sin exposición | El cálculo corre localmente en la app (`ProgressService`) sobre los datos del propio usuario. | ✅ N/A |

## 3.3 Metodología de riesgo

Riesgo = **Probabilidad × Impacto**, cada uno de 1 (bajo) a 3 (alto), siguiendo la versión simplificada del *OWASP Risk Rating Methodology*.

| Puntaje | 1–2 | 3–4 | 6 | 9 |
|---------|-----|-----|---|---|
| Nivel | Bajo | Medio | Alto | Crítico |

El riesgo **inicial** corresponde al código original (antes de este trabajo); el **residual**, al estado después de las correcciones.

## 3.4 Amenazas por categoría STRIDE

### S — Spoofing (suplantación)

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| S-01 | Adivinar o rociar contraseñas (*credential stuffing*) | T03 | A01 | 2×3 = **6** | Política de 8+ caracteres con letras y números (`Validators.password`); límite de intentos de Firebase Auth; mensajes genéricos | 1×3 = 3 |
| S-02 | Escribir datos sin sesión con el uid compartido `'guest'` | T03 | A03 | 2×2 = **4** | `AuthGuard.requireUid()`; las reglas exigen `request.auth != null` | 1×1 = 1 |
| S-03 | Robar el token de sesión del celular (respaldo ADB o de la nube) | T02/físico | A01 | 2×3 = **6** | `allowBackup="false"`, `fullBackupContent="false"`; el token vive en almacenamiento privado del SDK y expira en 1 h | 1×3 = 3 |
| S-04 | Poner en su perfil el correo de otra persona | T01 | A02 | 2×1 = 2 | Regla: `correo == request.auth.token.email` | 1×1 = 1 |

### T — Tampering (manipulación)

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| T-01 | Modificar peticiones en tránsito | T02 | A01–A03 | 1×3 = 3 | TLS del SDK; `cleartextTrafficPermitted="false"`; solo CA del sistema | 1×2 = 2 |
| T-02 | Escribir campos arbitrarios o tipos inválidos (`peso: "<script>"`, `isAdmin: true`, títulos de 1 MB) llamando la API directo | T01 | A03 | 3×2 = **6** | Validación de esquema en reglas (`hasOnly`, tipos, regex, tamaños) y en la app | 1×1 = 1 |
| T-03 | Cambiar el `uid` de un documento para robarlo o "regalarlo" | T01 | A03 | 3×2 = **6** | `uidUnchanged()` en `update`; `ownsIncoming()` en `create` | 1×1 = 1 |
| T-04 | Distribuir un APK alterado firmado con la llave de debug pública | Externo | A04 | 2×3 = **6** | Firma de release con llave propia en `key.properties` (fuera de git); APK ofuscado en CI | 1×3 = 3 |

### R — Repudiation (repudio)

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| R-01 | El usuario niega haber editado o borrado una rutina | T01 | A03 | 2×1 = 2 | Evento en `auditoria` con uid, acción, recurso y hora del servidor | 1×1 = 1 |
| R-02 | Alterar o borrar la bitácora | T01 | — | 3×2 = **6** (no existía) | Reglas: `read, update, delete: if false` | 1×1 = 1 |
| R-03 | Fechar series con la hora del celular (*backdating*) o reescribir el historial | T01 | A03 | 3×1 = 3 | `fecha == request.time` (`FieldValue.serverTimestamp()`); `historial_series` sin `update` | 1×1 = 1 |
| R-04 | Pérdida de historial por borrado definitivo | Usuario | A03 | 2×2 = **4** | Borrado lógico de rutinas | 1×1 = 1 |

### I — Information Disclosure (divulgación)

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| I-01 | Leer rutinas, historial o perfil de otros usuarios. Sin `firestore.rules` versionadas, el proyecto queda con las reglas de la consola; en "modo prueba" **todo es público**. | T01/T03 | A02, A03 | 3×3 = **9** | Reglas por dueño en cada colección; *default deny*; pruebas automáticas en CI | 1×3 = 3 |
| I-02 | Enumerar cuentas por los mensajes "No existe ningún usuario con este correo" / "Este correo ya está registrado" | T03 | A02 | 3×1 = 3 | Mensaje genérico; activar *Email enumeration protection* en Firebase Auth | 1×1 = 1 |
| I-03 | Errores internos de Firestore mostrados en pantalla (`${snapshot.error}`) | T01 | — | 2×1 = 2 | Mensaje genérico; detalle solo en el log de debug | 1×1 = 1 |
| I-04 | Datos en logcat por `print()` en release | Malware local | A01–A03 | 2×2 = **4** | `AppLog` escribe solo con `kDebugMode` | 1×1 = 1 |
| I-05 | Interceptar credenciales en red | T02 | A01 | 1×3 = 3 | TLS + solo CA del sistema | 1×3 = 3 |
| I-06 | Secretos en el repositorio | Externo | A01, A04 | 2×3 = **6** | Gitleaks en CI; `key.properties` y `*.jks` en `.gitignore`. Las API keys de Firebase son públicas por diseño (ver V-12) | 1×2 = 2 |

### D — Denial of Service

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| D-01 | Peticiones masivas contra el login | T03 | Disponibilidad | 2×2 = **4** | Límite de intentos de Firebase Auth; App Check (recomendado) | 2×1 = 2 |
| D-02 | Inflar documentos (listas de miles de ejercicios, textos enormes) para subir costos | T01 | Disponibilidad / costo | 3×2 = **6** | Límites de tamaño en reglas (30 ejercicios, 60 caracteres, etc.); alertas de presupuesto en GCP | 1×2 = 2 |
| D-03 | Consultas de historial sin límite | Usuario | Disponibilidad | 2×1 = 2 | Recomendación: `.limit()` y paginación en `ProgressService` | 2×1 = 2 |

### E — Elevation of Privilege

| ID | Amenaza | Actor | Activo | P×I inicial | Mitigación | P×I residual |
|----|---------|-------|--------|-------------|-----------|--------------|
| E-01 | **IDOR/BOLA**: editar o borrar la rutina de otro usuario conociendo su ID (`updateRoutine(routineId)` y `deleteRoutine(routineId)` no revisaban al dueño) | T01 | A03 | 3×3 = **9** | `ownsExisting()` en las reglas + `_assertOwner()` en la app | 1×3 = 3 |
| E-02 | Escribir en el catálogo de ejercicios | T01 | Integridad | 1×2 = 2 | El catálogo no existe en la BD; *default deny* | 1×1 = 1 |
| E-03 | Escribir campos de privilegio (`isAdmin`, `role`) en el perfil | T01 | — | 3×2 = **6** | `keys().hasOnly([...])` en `users` | 1×1 = 1 |

## 3.5 Riesgos residuales y recomendaciones

| Riesgo | Por qué queda | Recomendación |
|--------|---------------|---------------|
| Bots contra Firestore/Auth (T03) | Sin App Check, cualquiera con la API key puede llamar la API (las reglas igual limitan qué puede hacer) | Activar **Firebase App Check** con Play Integrity y exigirlo en Firestore y Auth |
| API key sin restricciones | La key es pública por diseño | En Google Cloud Console, restringir la key Android al paquete y huella SHA-1 de la app |
| Enumeración por el endpoint de Auth | La API de Identity Toolkit puede revelar si el correo existe | Activar *Email enumeration protection* en Firebase Authentication |
| Historial sin paginación | No se cambió la lógica de `ProgressService` | Paginar con `.limit()` |
| Auditoría escrita por el cliente | Un cliente modificado puede **omitir** registrar un evento (no puede falsificarlo ni borrarlo) | Mover la auditoría a Cloud Functions con *triggers* `onWrite` |
| Eliminación de cuenta | Firebase exige login reciente para `user.delete()`; si falla, los datos ya se borraron pero la cuenta queda | Pedir reautenticación antes de `eliminarCuenta()` |
