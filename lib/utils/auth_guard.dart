import 'package:firebase_auth/firebase_auth.dart';

/// Se lanza cuando una operación necesita sesión y no la hay.
class NotAuthenticatedException implements Exception {
  @override
  String toString() => 'Se requiere iniciar sesión.';
}

/// Punto único para obtener la identidad del usuario (control C02).
///
/// Antes, varias pantallas usaban `currentUser?.uid ?? 'guest'`: sin sesión,
/// los datos se escribían bajo un uid compartido. Ahora toda escritura exige
/// un usuario autenticado y la identidad sale siempre de Firebase Auth,
/// nunca de un parámetro que pueda manipularse.
class AuthGuard {
  AuthGuard._();

  static String? get uidOrNull => FirebaseAuth.instance.currentUser?.uid;

  static String requireUid() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw NotAuthenticatedException();
    return uid;
  }
}
