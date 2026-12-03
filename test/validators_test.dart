// Pruebas unitarias de la validación de entradas (control C04).
// Corren en el pipeline con `flutter test`.

import 'package:flutter_test/flutter_test.dart';
import 'package:gymbook/utils/validators.dart';

void main() {
  group('Validators.password (CWE-521)', () {
    test('rechaza contraseñas cortas', () {
      expect(Validators.password('abc123'), isNotNull);
    });
    test('rechaza contraseñas sin números o sin letras', () {
      expect(Validators.password('abcdefgh'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
    });
    test('rechaza contraseñas de más de 128 caracteres', () {
      expect(Validators.password('a1' * 65), isNotNull);
    });
    test('acepta una contraseña de 8+ con letras y números', () {
      expect(Validators.password('gymbook2026'), isNull);
    });
  });

  group('Validators.email', () {
    test('acepta un correo normal', () {
      expect(Validators.email('alice@example.com'), isNull);
    });
    test('rechaza formatos inválidos', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('alice'), isNotNull);
      expect(Validators.email('alice@'), isNotNull);
      expect(Validators.email('a lice@example.com'), isNotNull);
    });
  });

  group('Validators.routineTitle', () {
    test('acepta títulos de 1 a 60 caracteres', () {
      expect(Validators.routineTitle('Pierna'), isNull);
      expect(Validators.routineTitle('x' * 60), isNull);
    });
    test('rechaza vacío, solo espacios o más de 60', () {
      expect(Validators.routineTitle(''), isNotNull);
      expect(Validators.routineTitle('   '), isNotNull);
      expect(Validators.routineTitle('x' * 61), isNotNull);
    });
    test('rechaza caracteres de control', () {
      expect(Validators.routineTitle('Pierna\u0000'), isNotNull);
    });
  });

  group('Validators.exerciseCount', () {
    test('entre 1 y 30 ejercicios', () {
      expect(Validators.exerciseCount(0), isNotNull);
      expect(Validators.exerciseCount(1), isNull);
      expect(Validators.exerciseCount(30), isNull);
      expect(Validators.exerciseCount(31), isNotNull);
    });
  });

  group('Validators.weight (mismo formato que numText() en firestore.rules)', () {
    test('acepta vacío, enteros y hasta 2 decimales', () {
      expect(Validators.weight(''), isNull);
      expect(Validators.weight('60'), isNull);
      expect(Validators.weight('62.5'), isNull);
      expect(Validators.weight('102.25'), isNull);
    });
    test('rechaza texto, negativos, notación científica e inyección', () {
      expect(Validators.weight('abc'), isNotNull);
      expect(Validators.weight('-5'), isNotNull);
      expect(Validators.weight('1e3'), isNotNull);
      expect(Validators.weight('<script>'), isNotNull);
      expect(Validators.weight("1' OR '1'='1"), isNotNull);
      expect(Validators.weight('62.555'), isNotNull);
    });
    test('rechaza pesos irreales', () {
      expect(Validators.weight('5000'), isNotNull);
    });
  });

  group('Validators.reps y minutes', () {
    test('reps entre 1 y 1000', () {
      expect(Validators.reps(''), isNotNull);
      expect(Validators.reps('0'), isNotNull);
      expect(Validators.reps('8'), isNull);
      expect(Validators.reps('8.5'), isNotNull);
      expect(Validators.reps('1001'), isNotNull);
    });
    test('minutos entre 1 y 1440', () {
      expect(Validators.minutes('30'), isNull);
      expect(Validators.minutes('0'), isNotNull);
      expect(Validators.minutes('1441'), isNotNull);
    });
  });

  group('Validators.nickname', () {
    test('máximo 40 caracteres', () {
      expect(Validators.nickname('Ali'), isNull);
      expect(Validators.nickname('x' * 41), isNotNull);
    });
  });
}
