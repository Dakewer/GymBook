// Pruebas de seguridad de firestore.rules (GymBook).
//
// Cada prueba simula a un actor del modelo de amenazas:
//   - alice   : usuaria legítima, dueña de los datos
//   - mallory : T01, usuario registrado que intenta leer o escribir datos ajenos
//   - anónimo : T03, atacante externo sin sesión que pega directo a la API
//
// Se ejecutan contra el emulador de Firestore. Por defecto se cargan las
// reglas de producción (../../firestore.rules). Con RULES_FILE se puede
// cargar otro archivo, p. ej. las reglas "modo prueba" para medir el "antes".

import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, addDoc,
  collection, query, where, getDocs, serverTimestamp, Timestamp,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const rulesPath = process.env.RULES_FILE
  ? resolve(here, '..', process.env.RULES_FILE)
  : resolve(here, '..', '..', '..', 'firestore.rules');

let env;
const ALICE = 'alice-uid';
const MALLORY = 'mallory-uid';

const alice = () =>
  env.authenticatedContext(ALICE, { email: 'alice@example.com' }).firestore();
const mallory = () =>
  env.authenticatedContext(MALLORY, { email: 'mallory@example.com' }).firestore();
const anon = () => env.unauthenticatedContext().firestore();

const rutinaValida = (uid) => ({
  uid,
  title: 'Pierna',
  exerciseIds: ['0001', '0002'],
  deleted: false,
  updatedAt: serverTimestamp(),
});

const serieValida = (uid) => ({
  uid,
  routineId: 'r-alice',
  routineTitle: 'Pierna',
  exerciseId: '0001',
  exerciseName: 'Sentadilla',
  peso: '100',
  reps: '8',
  minutos: '',
  registro: '100 kg x 8 reps',
  fecha: serverTimestamp(),
});

// Datos semilla escritos sin reglas (como si ya existieran en producción).
async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', ALICE), {
      nombre: 'Alice', correo: 'alice@example.com', apodo: 'ali',
      dailyGoals: { targetCalories: 500, targetMinutes: 45 },
    });
    await setDoc(doc(db, 'users', ALICE, 'sessions', 's1'), {
      id: 's1', date: Timestamp.now(), durationMinutes: 50,
      caloriesBurned: 400, routineId: 'r-alice', routineTitle: 'Pierna',
    });
    await setDoc(doc(db, 'rutinas', 'r-alice'), {
      uid: ALICE, title: 'Pierna', exerciseIds: ['0001'], deleted: false,
      updatedAt: Timestamp.now(),
    });
    await setDoc(doc(db, 'historial_series', 'h-alice'), {
      ...serieValida(ALICE), fecha: Timestamp.now(),
    });
    await setDoc(doc(db, 'progreso_ejercicios', `${ALICE}_0001`), {
      uid: ALICE, exerciseId: '0001', exerciseName: 'Sentadilla', peso: '100',
      reps: '8', minutos: '', registro: '100 kg x 8 reps', fecha: Timestamp.now(),
    });
    await setDoc(doc(db, 'auditoria', 'a1'), {
      uid: ALICE, accion: 'rutina_crear', recurso: 'r-alice', fecha: Timestamp.now(),
    });
  });
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-gymbook',
    firestore: { rules: readFileSync(rulesPath, 'utf8'), host: '127.0.0.1', port: 8080 },
  });
  console.log(`      Reglas cargadas: ${rulesPath}`);
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed();
});

after(async () => env && env.cleanup());

// ---------------------------------------------------------------------------
describe('Spoofing: sin sesión no hay acceso (T03)', () => {
  it('[S1] un anónimo no puede leer el perfil de alice', async () => {
    await assertFails(getDoc(doc(anon(), 'users', ALICE)));
  });
  it('[S2] un anónimo no puede crear rutinas', async () => {
    await assertFails(addDoc(collection(anon(), 'rutinas'), rutinaValida(ALICE)));
  });
  it('[S3] un anónimo no puede descargar todo el historial', async () => {
    await assertFails(getDocs(collection(anon(), 'historial_series')));
  });
  it('[S4] mallory no puede poner en su perfil el correo de alice', async () => {
    await assertFails(setDoc(doc(mallory(), 'users', MALLORY),
      { nombre: 'M', correo: 'alice@example.com' }));
  });
});

// ---------------------------------------------------------------------------
describe('Elevation of Privilege / IDOR: datos de otro usuario (T01)', () => {
  it('[E1] mallory no puede leer la rutina de alice por su ID', async () => {
    await assertFails(getDoc(doc(mallory(), 'rutinas', 'r-alice')));
  });
  it('[E2] mallory no puede listar todas las rutinas sin filtrar por su uid', async () => {
    await assertFails(getDocs(collection(mallory(), 'rutinas')));
  });
  it('[E3] mallory no puede consultar where(uid == alice)', async () => {
    await assertFails(getDocs(query(collection(mallory(), 'rutinas'),
      where('uid', '==', ALICE))));
  });
  it('[E4] mallory no puede editar la rutina de alice (updateRoutine)', async () => {
    await assertFails(updateDoc(doc(mallory(), 'rutinas', 'r-alice'),
      { title: 'hackeada', exerciseIds: ['0001'], deleted: false, updatedAt: serverTimestamp() }));
  });
  it('[E5] mallory no puede borrar la rutina de alice (deleteRoutine)', async () => {
    await assertFails(deleteDoc(doc(mallory(), 'rutinas', 'r-alice')));
  });
  it('[E6] mallory no puede crear una rutina a nombre de alice', async () => {
    await assertFails(addDoc(collection(mallory(), 'rutinas'), rutinaValida(ALICE)));
  });
  it('[E7] mallory no puede leer el perfil de alice (edad, peso, estatura)', async () => {
    await assertFails(getDoc(doc(mallory(), 'users', ALICE)));
  });
  it('[E8] mallory no puede leer las sesiones de alice', async () => {
    await assertFails(getDocs(collection(mallory(), 'users', ALICE, 'sessions')));
  });
  it('[E9] mallory no puede sobrescribir el progreso de alice', async () => {
    await assertFails(setDoc(doc(mallory(), 'progreso_ejercicios', `${ALICE}_0001`), {
      uid: MALLORY, exerciseId: '0001', exerciseName: 'x', peso: '1', reps: '1',
      minutos: '', registro: 'x', fecha: serverTimestamp(),
    }));
  });
  it('[E10] mallory no puede leer el historial de series de alice', async () => {
    await assertFails(getDoc(doc(mallory(), 'historial_series', 'h-alice')));
  });
  it('[E11] nadie puede escribir en el catálogo de ejercicios', async () => {
    await assertFails(setDoc(doc(alice(), 'ejercicios', '0001'), { name: 'x' }));
  });
  it('[E12] mallory no puede "regalarse" la rutina de alice cambiando el uid', async () => {
    await assertFails(updateDoc(doc(mallory(), 'rutinas', 'r-alice'), { uid: MALLORY }));
  });
});

// ---------------------------------------------------------------------------
describe('Tampering: validación de datos en el servidor (C04)', () => {
  it('[T1] rechaza un título de rutina de más de 60 caracteres', async () => {
    await assertFails(addDoc(collection(alice(), 'rutinas'),
      { ...rutinaValida(ALICE), title: 'x'.repeat(61) }));
  });
  it('[T2] rechaza un peso que no es número', async () => {
    await assertFails(addDoc(collection(alice(), 'historial_series'),
      { ...serieValida(ALICE), peso: '<script>alert(1)</script>' }));
  });
  it('[T3] rechaza campos extra en el perfil (p. ej. isAdmin)', async () => {
    await assertFails(updateDoc(doc(alice(), 'users', ALICE), { isAdmin: true }));
  });
  it('[T4] rechaza una fecha de serie puesta por el cliente (backdating)', async () => {
    await assertFails(addDoc(collection(alice(), 'historial_series'),
      { ...serieValida(ALICE), fecha: Timestamp.fromDate(new Date('2020-01-01')) }));
  });
  it('[T5] rechaza metas diarias fuera de rango', async () => {
    await assertFails(updateDoc(doc(alice(), 'users', ALICE),
      { dailyGoals: { targetCalories: 999999, targetMinutes: 45 } }));
  });
  it('[T6] rechaza una rutina con 500 ejercicios (abuso de almacenamiento)', async () => {
    await assertFails(addDoc(collection(alice(), 'rutinas'),
      { ...rutinaValida(ALICE), exerciseIds: Array(500).fill('0001') }));
  });
});

// ---------------------------------------------------------------------------
describe('Repudiation: historial y auditoría', () => {
  it('[R1] el historial de series no se puede reescribir', async () => {
    await assertFails(updateDoc(doc(alice(), 'historial_series', 'h-alice'), { peso: '300' }));
  });
  it('[R2] la bitácora de auditoría no se puede leer desde la app', async () => {
    await assertFails(getDoc(doc(alice(), 'auditoria', 'a1')));
  });
  it('[R3] la bitácora de auditoría no se puede borrar', async () => {
    await assertFails(deleteDoc(doc(alice(), 'auditoria', 'a1')));
  });
  it('[R4] no se puede registrar un evento a nombre de otro usuario', async () => {
    await assertFails(addDoc(collection(mallory(), 'auditoria'),
      { uid: ALICE, accion: 'rutina_borrar', recurso: 'r-alice', fecha: serverTimestamp() }));
  });
});

// ---------------------------------------------------------------------------
describe('Funcionalidad legítima (no debe romperse)', () => {
  it('[P1] alice crea, lee y edita su rutina', async () => {
    const db = alice();
    const ref = await assertSucceeds(addDoc(collection(db, 'rutinas'), rutinaValida(ALICE)));
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(updateDoc(ref,
      { title: 'Pierna 2', exerciseIds: ['0003'], deleted: false, updatedAt: serverTimestamp() }));
  });
  it('[P2] alice consulta sus rutinas con where(uid == alice)', async () => {
    await assertSucceeds(getDocs(query(collection(alice(), 'rutinas'),
      where('uid', '==', ALICE))));
  });
  it('[P3] alice hace borrado lógico de su rutina', async () => {
    await assertSucceeds(updateDoc(doc(alice(), 'rutinas', 'r-alice'), {
      deleted: true, deletedAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));
  });
  it('[P4] alice guarda una serie y su último progreso', async () => {
    await assertSucceeds(addDoc(collection(alice(), 'historial_series'), serieValida(ALICE)));
    const { routineId, routineTitle, ...prog } = serieValida(ALICE);
    await assertSucceeds(setDoc(doc(alice(), 'progreso_ejercicios', `${ALICE}_0001`), prog));
  });
  it('[P5] alice actualiza su perfil, metas y sesiones', async () => {
    const db = alice();
    await assertSucceeds(setDoc(doc(db, 'users', ALICE), {
      nombre: 'Alice', correo: 'alice@example.com', token: 'fcm-token',
      ultimoAcceso: serverTimestamp(),
    }, { merge: true }));
    await assertSucceeds(updateDoc(doc(db, 'users', ALICE), { apodo: 'Ali' }));
    await assertSucceeds(setDoc(doc(db, 'users', ALICE),
      { dailyGoals: { targetCalories: 600, targetMinutes: 60 } }, { merge: true }));
    await assertSucceeds(setDoc(doc(db, 'users', ALICE, 'sessions', 's2'), {
      id: 's2', date: Timestamp.now(), durationMinutes: 30, caloriesBurned: 200,
      routineId: 'r-alice', routineTitle: 'Pierna',
    }));
  });
  it('[P6] alice registra un evento de auditoría con la hora del servidor', async () => {
    await assertSucceeds(addDoc(collection(alice(), 'auditoria'),
      { uid: ALICE, accion: 'rutina_crear', recurso: 'r-alice', fecha: serverTimestamp() }));
  });
  it('[P7] alice elimina su cuenta (borra todos sus datos)', async () => {
    const db = alice();
    await assertSucceeds(deleteDoc(doc(db, 'rutinas', 'r-alice')));
    await assertSucceeds(deleteDoc(doc(db, 'historial_series', 'h-alice')));
    await assertSucceeds(deleteDoc(doc(db, 'progreso_ejercicios', `${ALICE}_0001`)));
    await assertSucceeds(deleteDoc(doc(db, 'users', ALICE, 'sessions', 's1')));
    await assertSucceeds(deleteDoc(doc(db, 'users', ALICE)));
  });
});
