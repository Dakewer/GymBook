import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:gymbook/data/dummy_data.dart';
import 'package:gymbook/models/exercise.dart';
import 'package:gymbook/utils/app_log.dart';
import 'package:gymbook/utils/auth_guard.dart';
import 'package:gymbook/utils/validators.dart';

// ---------------------------------------------------------------------------
// Acceso a Firestore de GymBook.
//
// Reglas de seguridad aplicadas aquí (ver docs/05-correccion-vulnerabilidades.md):
//  - La identidad SIEMPRE sale de Firebase Auth (AuthGuard), nunca de un
//    parámetro. Antes, las pantallas mandaban el uid o 'guest'.        [C02]
//  - Antes de editar o borrar una rutina se verifica que sea del usuario.
//    firestore.rules hace la misma verificación en el servidor.        [C05]
//  - Se validan los datos con Validators antes de escribir.             [C04]
//  - Las fechas usan la hora del servidor, no la del celular.           [R03]
//  - Borrar una rutina es borrado lógico y deja evento de auditoría.    [R01]
// ---------------------------------------------------------------------------

final FirebaseFirestore _db = FirebaseFirestore.instance;

class NotOwnerException implements Exception {
  @override
  String toString() => 'El recurso no pertenece al usuario actual.';
}

class InvalidDataException implements Exception {
  final String message;
  InvalidDataException(this.message);
  @override
  String toString() => message;
}

List<Exercise> findExercisesByIds(List<String> ids) {
  final allExercises = temp_exercises.expand((cat) => cat.exercises).toList();
  final List<Exercise> result = [];

  for (final id in ids) {
    final index = allExercises.indexWhere((ex) => ex.id == id);
    if (index != -1) {
      result.add(allExercises[index]);
    }
  }
  return result;
}

/// Verifica que la rutina exista y sea del usuario actual (defensa en
/// profundidad; firestore.rules también lo exige).
Future<void> _assertOwner(String routineId, String uid) async {
  final snap = await _db.collection('rutinas').doc(routineId).get();
  final data = snap.data();
  if (!snap.exists || data == null || data['uid'] != uid) {
    throw NotOwnerException();
  }
}

/// Registra un evento en la bitácora append-only. Si falla no interrumpe
/// la acción del usuario, pero queda en el log de debug.
Future<void> _audit(String uid, String accion, String recurso) async {
  try {
    await _db.collection('auditoria').add({
      'uid': uid,
      'accion': accion,
      'recurso': recurso,
      'fecha': FieldValue.serverTimestamp(),
    });
  } catch (e) {
    AppLog.e('No se pudo registrar auditoría', e);
  }
}

void _validateRoutine(String title, List<String> exerciseIds) {
  final error = Validators.routineTitle(title) ??
      Validators.exerciseCount(exerciseIds.length);
  if (error != null) throw InvalidDataException(error);
}

/// Una rutina con borrado lógico no se muestra en la app.
bool isActiveRoutine(DocumentSnapshot doc) {
  final data = doc.data() as Map<String, dynamic>?;
  return data != null && data['deleted'] != true;
}

// ----------------------------------------------------------------- rutinas

/// Regresa true si se guardó. Lanza InvalidDataException si los datos no son válidos.
Future<bool> addRoutine(String title, List<String> exerciseIds) async {
  final uid = AuthGuard.requireUid();
  _validateRoutine(title, exerciseIds);
  try {
    final ref = await _db.collection('rutinas').add({
      'uid': uid,
      'title': title.trim(),
      'exerciseIds': exerciseIds,
      'deleted': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _audit(uid, 'rutina_crear', ref.id);
    return true;
  } catch (e) {
    AppLog.e('Error al agregar rutina', e);
    return false;
  }
}

/// Solo las rutinas del usuario actual. firestore.rules rechaza cualquier
/// consulta que no filtre por el uid de la sesión.
Stream<QuerySnapshot> getRoutinesStream() {
  final uid = AuthGuard.requireUid();
  return _db.collection('rutinas').where('uid', isEqualTo: uid).snapshots();
}

Future<bool> updateRoutine(
    String routineId, String title, List<String> exerciseIds) async {
  final uid = AuthGuard.requireUid();
  _validateRoutine(title, exerciseIds);
  try {
    await _assertOwner(routineId, uid);
    await _db.collection('rutinas').doc(routineId).update({
      'title': title.trim(),
      'exerciseIds': exerciseIds,
      'deleted': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _audit(uid, 'rutina_editar', routineId);
    return true;
  } catch (e) {
    AppLog.e('Error al actualizar rutina', e);
    return false;
  }
}

/// Borrado lógico: la rutina se marca como borrada y deja de mostrarse,
/// pero el historial queda para auditoría. El borrado físico solo ocurre
/// cuando el usuario elimina su cuenta (user_service.eliminarCuenta).
Future<bool> deleteRoutine(String routineId) async {
  final uid = AuthGuard.requireUid();
  try {
    await _assertOwner(routineId, uid);
    await _db.collection('rutinas').doc(routineId).update({
      'deleted': true,
      'deletedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _audit(uid, 'rutina_borrar', routineId);
    return true;
  } catch (e) {
    AppLog.e('Error al eliminar rutina', e);
    return false;
  }
}

// ------------------------------------------------------------- progreso

/// Guarda una serie en el historial y actualiza el último registro del
/// ejercicio en una sola escritura atómica (batch).
Future<bool> saveExerciseProgress({
  required String routineId,
  required String routineTitle,
  required String exerciseId,
  required String exerciseName,
  required String registro,
  String peso = '',
  String reps = '',
  String minutos = '',
}) async {
  final uid = AuthGuard.requireUid();

  final batch = _db.batch();
  final serie = <String, dynamic>{
    'uid': uid,
    'exerciseId': exerciseId,
    'exerciseName': exerciseName,
    'peso': peso.trim(),
    'reps': reps.trim(),
    'minutos': minutos.trim(),
    'registro': registro,
    'fecha': FieldValue.serverTimestamp(),
  };

  batch.set(_db.collection('historial_series').doc(), {
    ...serie,
    'routineId': routineId,
    'routineTitle': routineTitle,
  });
  batch.set(
    _db.collection('progreso_ejercicios').doc('${uid}_$exerciseId'),
    serie,
  );

  try {
    await batch.commit();
    return true;
  } catch (e) {
    AppLog.e('Error al guardar la serie', e);
    return false;
  }
}

Stream<DocumentSnapshot> getLastExerciseProgressStream(String exerciseId) {
  final uid = AuthGuard.requireUid();
  return _db.collection('progreso_ejercicios').doc('${uid}_$exerciseId').snapshots();
}
