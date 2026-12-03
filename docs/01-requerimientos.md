# 1. Requerimientos del sistema

> Rúbrica, criterio 2: *definición clara de requerimientos, referencias y documentación adecuada, arquitectura bien definida.*

## 1.1 Descripción del sistema

GymBook es una app móvil (Flutter) para llevar un historial de entrenamiento en el gimnasio. El usuario crea rutinas por día, agrega ejercicios de un catálogo, registra peso, repeticiones y series, y ve gráficas de su progreso. No es un entrenador; es una bitácora personal.

## 1.2 Requerimientos funcionales

| ID | Requerimiento | Implementación |
|----|---------------|----------------|
| RF-01 | Registro con correo y contraseña o con Google | `register_screen.dart`, Firebase Auth |
| RF-02 | Inicio y cierre de sesión | `login_screen.dart`, `settings_screen.dart` |
| RF-03 | Crear, editar y borrar rutinas con ejercicios del catálogo | `create_routine_screen.dart`, `firestore_service.dart` |
| RF-04 | Registrar series (peso y repeticiones, o minutos en cardio) durante el entrenamiento | `active_workout_screen.dart` |
| RF-05 | Consultar el último registro de cada ejercicio | `progreso_ejercicios` |
| RF-06 | Ver progreso diario (calorías, minutos) y calendario de entrenamientos | `progress_screen.dart`, `progress_service.dart` |
| RF-07 | Editar perfil: apodo y foto | `profile_screen.dart` |
| RF-08 | Eliminar la cuenta y todos sus datos | `user_service.eliminarCuenta()` |

## 1.3 Requerimientos de seguridad

Cada requerimiento sale de una amenaza del modelo STRIDE (ver [03](03-modelo-de-amenazas.md)) y se verifica en [04](04-pruebas-de-seguridad.md) y se apoya en un estándar.

| ID | Requerimiento | Amenaza | Referencia | Cómo se verifica |
|----|---------------|---------|------------|------------------|
| RS-01 | Toda operación sobre datos exige un usuario autenticado; la identidad se toma del token verificado, nunca de un parámetro del cliente. | Spoofing | OWASP MASVS-AUTH-1, ASVS V2 | Tests S1–S4 de reglas |
| RS-02 | Un usuario solo puede leer, editar o borrar sus propios datos. | Elevation of Privilege (IDOR/BOLA) | OWASP API1:2023, CWE-639 | Tests E1–E12, pentest A1–A6 |
| RS-03 | El servidor valida tipo, formato y tamaño de cada campo escrito. | Tampering | ASVS V5, CWE-20 | Tests T1–T6 |
| RS-04 | Contraseñas de mínimo 8 caracteres con letras y números; se guardan solo como hash con sal. | Spoofing | NIST SP 800-63B §5.1.1, CWE-521 | `validators_test.dart` |
| RS-05 | Los mensajes de error de autenticación no revelan si una cuenta existe. | Information Disclosure | ASVS V2.2, CWE-204 | Regla Semgrep `gymbook-enumeracion-de-usuarios` |
| RS-06 | Todo el tráfico va por TLS; la app no permite HTTP en claro. | Tampering / Info. Disclosure | MASVS-NETWORK-1, CWE-319 | `network_security_config.xml`, Semgrep |
| RS-07 | La app no escribe datos sensibles en logs ni muestra errores internos al usuario. | Information Disclosure | MASVS-STORAGE-2, CWE-532, CWE-209 | Semgrep `print-en-produccion`, `error-crudo-en-ui` |
| RS-08 | Las acciones sobre rutinas y cuentas dejan rastro con hora del servidor que el usuario no puede alterar. El historial de series no se reescribe. | Repudiation | ASVS V7, CWE-778 | Tests R1–R4 |
| RS-09 | Los datos locales de sesión no se pueden extraer con respaldos del sistema. | Information Disclosure | MASVS-STORAGE-1 | `allowBackup="false"`, Semgrep |
| RS-10 | El APK de release se firma con una llave privada del equipo, fuera del repositorio. | Tampering | MASVS-RESILIENCE-2 | Semgrep `release-firmado-con-debug`, Gitleaks |
| RS-11 | Ningún secreto se sube al repositorio. | Information Disclosure | CWE-798 | Gitleaks en el pipeline |
| RS-12 | Las dependencias no tienen vulnerabilidades conocidas al momento de publicar. | Varias | OWASP Top 10 A06:2021 | OSV-Scanner, Dependabot |
| RS-13 | Las consultas y escrituras están acotadas (límites de tamaño) para no agotar recursos. | Denial of Service | API4:2023 | Tests T5–T6 |

## 1.4 Requerimientos no funcionales

- **Disponibilidad**: la base de datos y la autenticación son servicios administrados (Firebase); la app sigue funcionando sin conexión gracias a la caché local de Firestore.
- **Privacidad**: se guardan los datos mínimos: nombre, correo, apodo y metas. El usuario puede borrar todo desde la app (RF-08).
- **Mantenibilidad**: toda escritura a Firestore pasa por `lib/services/`. Las pantallas no construyen documentos directamente.

## 1.5 Referencias

- OWASP Mobile Application Security Verification Standard (MASVS) v2 — <https://mas.owasp.org/MASVS/>
- OWASP Application Security Verification Standard (ASVS) 4.0.3 — <https://owasp.org/www-project-application-security-verification-standard/>
- OWASP API Security Top 10 (2023) — <https://owasp.org/API-Security/editions/2023/en/0x11-t10/>
- NIST SP 800-63B, Digital Identity Guidelines — <https://pages.nist.gov/800-63-3/sp800-63b.html>
- MITRE CWE — <https://cwe.mitre.org/>
- Firebase, *Get started with Cloud Firestore Security Rules* — <https://firebase.google.com/docs/firestore/security/get-started>
- Firebase, *Fix insecure rules* — <https://firebase.google.com/docs/firestore/security/insecure-rules>
- Microsoft, *STRIDE threat model* — <https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats>
