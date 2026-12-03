import 'package:flutter/foundation.dart';

/// Logger de la app (amenaza: Information Disclosure, CWE-532).
///
/// Sustituye a print(). En builds de release no escribe nada, para que los
/// errores de Firestore, IDs de documentos o rutas no queden en el logcat
/// del dispositivo, donde otras herramientas pueden leerlos.
class AppLog {
  AppLog._();

  static void d(String message) {
    if (kDebugMode) debugPrint('[GymBook] $message');
  }

  static void e(String message, [Object? error]) {
    if (kDebugMode) debugPrint('[GymBook][ERROR] $message ${error ?? ''}');
  }
}
