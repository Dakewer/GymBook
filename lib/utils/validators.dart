// Validación de entradas del usuario (control C04 del modelo de amenazas).
//
// Estas reglas son las mismas que aplica firestore.rules en el servidor.
// La validación en la app es para dar buen feedback al usuario; la que
// realmente protege los datos es la de las reglas, porque la app se puede
// saltar llamando directo a la API de Firestore.
//
// Cada función regresa null si el valor es válido, o el mensaje de error.

class Validators {
  Validators._();

  static const int maxRoutineTitle = 60;
  static const int maxExercisesPerRoutine = 30;
  static const int maxNickname = 40;
  static const int minPassword = 8;
  static const int maxPassword = 128;

  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  // Igual que numText() en firestore.rules: hasta 4 enteros y 2 decimales.
  static final RegExp _decimal = RegExp(r'^[0-9]{1,4}(\.[0-9]{1,2})?$');
  static final RegExp _integer = RegExp(r'^[0-9]{1,4}$');
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  static String? email(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Ingresa tu correo.';
    if (v.length > 254 || !_email.hasMatch(v)) {
      return 'El formato del correo no es válido.';
    }
    return null;
  }

  /// Mínimo 8 caracteres, con al menos una letra y un número.
  static String? password(String value) {
    if (value.isEmpty) return 'Ingresa una contraseña.';
    if (value.length < minPassword) {
      return 'La contraseña debe tener al menos $minPassword caracteres.';
    }
    if (value.length > maxPassword) return 'La contraseña es demasiado larga.';
    final hasLetter = value.contains(RegExp(r'[A-Za-z]'));
    final hasDigit = value.contains(RegExp(r'[0-9]'));
    if (!hasLetter || !hasDigit) {
      return 'La contraseña debe incluir letras y números.';
    }
    return null;
  }

  static String? routineTitle(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Ponle un nombre a la rutina.';
    if (v.length > maxRoutineTitle) {
      return 'El nombre debe tener máximo $maxRoutineTitle caracteres.';
    }
    if (_controlChars.hasMatch(v)) return 'El nombre tiene caracteres no válidos.';
    return null;
  }

  static String? exerciseCount(int count) {
    if (count < 1) return 'Selecciona al menos un ejercicio.';
    if (count > maxExercisesPerRoutine) {
      return 'Una rutina puede tener máximo $maxExercisesPerRoutine ejercicios.';
    }
    return null;
  }

  static String? nickname(String value) {
    final v = value.trim();
    if (v.length > maxNickname) {
      return 'El apodo debe tener máximo $maxNickname caracteres.';
    }
    if (_controlChars.hasMatch(v)) return 'El apodo tiene caracteres no válidos.';
    return null;
  }

  /// Peso en kg. Vacío está permitido (ejercicios con peso corporal).
  static String? weight(String value) {
    final v = value.trim();
    if (v.isEmpty) return null;
    if (!_decimal.hasMatch(v)) return 'Peso no válido (ej. 60 o 62.5).';
    if (double.parse(v) > 1000) return 'El peso no puede pasar de 1000 kg.';
    return null;
  }

  static String? reps(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Ingresa las repeticiones.';
    if (!_integer.hasMatch(v)) return 'Repeticiones no válidas.';
    final n = int.parse(v);
    if (n < 1 || n > 1000) return 'Las repeticiones deben estar entre 1 y 1000.';
    return null;
  }

  static String? minutes(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Ingresa los minutos.';
    if (!_integer.hasMatch(v)) return 'Minutos no válidos.';
    final n = int.parse(v);
    if (n < 1 || n > 1440) return 'Los minutos deben estar entre 1 y 1440.';
    return null;
  }
}
