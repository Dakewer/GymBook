# Publicar `firestore.rules` en producción

**Para quién:** los administradores del proyecto de Firebase **`gymbook-a2ed8`**.
**Tiempo:** unos 15 minutos.
**Por qué es urgente:** el pentest del 3 de diciembre confirmó que hoy **cualquier usuario registrado puede leer, editar y borrar las rutinas de cualquier otro** (6 de 6 ataques con éxito, ver [07-pentest.md](07-pentest.md)).

> ⚠️ Revisen que la consola diga **gymbook-a2ed8** arriba a la izquierda. Es el proyecto que usa la app (`lib/firebase_options.dart`).

## Paso 1 · Captura del "antes" (1 min)

Firebase Console → **gymbook-a2ed8** → **Firestore Database** → pestaña **Reglas**.
Tomen captura de pantalla de las reglas actuales y guárdenla como `docs/evidencia/reglas-consola-antes.png`. Es la evidencia de la causa del problema.

## Paso 2 · Publicar las reglas (3 min)

1. Abran [`firestore.rules`](../firestore.rules) de la rama `seguridad/pipeline-y-reglas` y copien **todo** el contenido.
2. En la pestaña **Reglas**, borren lo que hay, peguen las reglas nuevas y den clic en **Publicar**.
3. Si la consola marca algún error, no publiquen: manden el mensaje a Carlos.

Si prefieren la terminal (la cuenta necesita ser Propietario o Editor):

```bash
npm install -g firebase-tools
firebase login
firebase deploy --only firestore:rules --project gymbook-a2ed8
```

**Si algo sale mal:** en la misma pestaña **Reglas** está el historial de versiones; ahí pueden regresar a la anterior con un clic.

## Paso 3 · Pentest "después" (2 min)

Desde la raíz del repo, en la rama `seguridad/pipeline-y-reglas`:

```powershell
$env:PYTHONIOENCODING="utf-8"
$env:FIREBASE_API_KEY="AIzaSyD7v7SswXZL5f5kHuak-qcrOfiQ2kYE0dM"
$env:FIREBASE_PROJECT_ID="gymbook-a2ed8"
mkdir security/reports -Force
python security/pentest/idor_check.py > security/reports/pentest-despues.txt
Get-Content security/reports/pentest-despues.txt -Encoding UTF8
```

**Esperado:** los 6 ataques en `PROTEGIDO` con HTTP 403 y `Resultado: 0 de 6 ataques tuvieron éxito.`

La API key es pública por diseño (va dentro de la app); lo que protege los datos son las reglas.

## Paso 4 · Probar la app (10 min)

⚠️ **La versión vieja de la app deja de poder guardar datos** en cuanto se publiquen las reglas. Instalen la de la rama `seguridad/pipeline-y-reglas` (`flutter run` con el celular conectado).

| # | Flujo | Resultado esperado | ✔ |
|---|-------|--------------------|---|
| 1 | Registrarse con correo y contraseña (8+ caracteres con letras y números) | Entra a la app | |
| 2 | Cerrar sesión e iniciar sesión otra vez | Entra; con contraseña mala dice "Correo o contraseña incorrectos." | |
| 3 | Iniciar sesión con Google | Entra | |
| 4 | Crear una rutina con 2–3 ejercicios | Aparece en la lista | |
| 5 | Editar esa rutina | Se guarda el cambio | |
| 6 | Iniciar entrenamiento y guardar 2 series (peso y reps) | "Serie guardada" y aparece el último registro | |
| 7 | Finalizar entrenamiento | Aparece en progreso y calendario | |
| 8 | Cambiar apodo y foto en el perfil | Se guardan | |
| 9 | Borrar la rutina | Desaparece de la lista | |
| 10 | Eliminar cuenta (con una cuenta de prueba) | Regresa a la bienvenida | |

Si algo falla, anoten la pantalla y el mensaje exacto. Si corren la app con `flutter run`, el log de la terminal muestra el error de Firestore (`PERMISSION_DENIED` y la regla que lo negó); cópienlo también.

## Paso 5 · Configuración recomendada en consola (opcional, 5 min)

Reducen los riesgos residuales V-05 y V-12 de [05-correccion-vulnerabilidades.md](05-correccion-vulnerabilidades.md):

- **Authentication → configuración**: activar *Email enumeration protection*.
- **Authentication → configuración**: *Password policy* con mínimo 8 caracteres, letras y números.
- **App Check**: registrar la app Android con Play Integrity (sin activar *enforcement* todavía).

## Paso 6 · Avisar

Manden a Carlos:

1. La captura del paso 1.
2. `security/reports/pentest-despues.txt`.
3. La tabla del paso 4 con ✔ o ✘.

Con eso se cierra la evidencia del pentest y se puede hacer merge del PR #1.
