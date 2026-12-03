# 2. Arquitectura

> Rúbrica, criterio 2: *arquitectura bien definida.* Requerimientos en [01](01-requerimientos.md).


> **Diferencia con el diagrama original del equipo.** El primer diagrama proponía *App → API REST propia → base de datos SQL*. La implementación usa **Firebase** como backend administrado: la app habla directo con Firebase Auth y Cloud Firestore, y **las reglas de seguridad de Firestore (`firestore.rules`) cumplen el papel de la API REST**: son el único punto donde se autoriza cada petición. El modelo de amenazas se actualizó a esta arquitectura (ver [03](03-modelo-de-amenazas.md) §3.2).

```mermaid
flowchart LR
  subgraph TB1["Frontera 1 · Dispositivo del usuario (no confiable)"]
    U([Usuario]) --> APP[App Flutter]
    APP <--> TOK[("A01 · Token de sesión\nalmacenamiento privado de la app")]
  end

  subgraph TB2["Frontera 2 · Google Cloud / Firebase (confiable)"]
    AUTH[Firebase Auth\nhash scrypt + emisión de ID token]
    RULES{{"firestore.rules\nC02 · C04 · C05"}}
    subgraph DB["Cloud Firestore · cifrado en reposo"]
      USERS[(users/uid\nA02 perfil y metas)]
      SES[(users/uid/sessions)]
      RUT[(rutinas\nA03)]
      HIS[(historial_series\nA03 · inmutable)]
      PRO[(progreso_ejercicios)]
      AUD[(auditoria\nappend-only)]
    end
  end

  CAT[["Catálogo de ejercicios\n(asset de solo lectura en la app)"]] --- APP
  APP -- "C01 · HTTPS/TLS 1.2+\ncorreo + contraseña" --> AUTH
  AUTH -- "ID token JWT RS256 (1 h)" --> APP
  APP -- "C01 · HTTPS + ID token" --> RULES
  RULES --> USERS & SES & RUT & HIS & PRO & AUD
```

## 2.1 Componentes

| Componente | Responsabilidad | Controles |
|------------|-----------------|-----------|
| App Flutter | UI, validación de entrada para feedback, cálculo de progreso local | Validators, AuthGuard, AppLog, network security config |
| Firebase Auth | Registro, login, Google Sign-In, hash de contraseñas (scrypt modificado), emisión y renovación de ID tokens (JWT firmado RS256, 1 h) | C02, C03, limitación de intentos (`too-many-requests`) |
| `firestore.rules` | Autenticación, propiedad del recurso, validación de esquema, inmutabilidad del historial y la auditoría | C02, C04, C05, R01, R03 |
| Cloud Firestore | Persistencia; cifrado en reposo AES-256 administrado por Google | A02 |
| Catálogo de ejercicios | Ejercicios empaquetados en la app (`dummy_data.dart` + imágenes). No existe en la base de datos, así que no se puede alterar. | E02 |

## 2.2 Modelo de datos

| Colección | Dueño | Campos | Reglas clave |
|-----------|-------|--------|--------------|
| `users/{uid}` | `uid` de la ruta | nombre, correo, apodo, foto, token FCM, ultimoAcceso, dailyGoals | solo el dueño; `correo` debe ser el del token |
| `users/{uid}/sessions/{id}` | `uid` de la ruta | date, durationMinutes, caloriesBurned, routineId, routineTitle | rangos 0–1440 min, 0–20000 kcal |
| `rutinas/{id}` | campo `uid` | title, exerciseIds, deleted, deletedAt, updatedAt | dueño inmutable; título 1–60; 1–30 ejercicios; borrado lógico |
| `historial_series/{id}` | campo `uid` | routineId, exerciseId, peso, reps, minutos, registro, fecha | sin `update`; `fecha == request.time` |
| `progreso_ejercicios/{uid}_{exerciseId}` | campo `uid` | igual que una serie | el ID debe empezar con el uid del token |
| `auditoria/{id}` | campo `uid` | accion, recurso, fecha | solo `create`; nadie lee ni borra desde la app |

## 2.3 Flujo de una petición

1. El usuario inicia sesión; la contraseña viaja por TLS a Firebase Auth, que la compara con su hash scrypt (C03).
2. Firebase Auth regresa un ID token (JWT RS256, 1 h) y un refresh token, que el SDK guarda en el almacenamiento privado de la app (A01). La contraseña nunca se guarda en el celular.
3. Cada lectura o escritura a Firestore lleva el ID token. Firestore lo verifica y lo expone en las reglas como `request.auth` (C02).
4. `firestore.rules` comprueba que el documento sea del usuario (C05) y que los datos tengan el formato correcto (C04). Si algo no cumple, responde `PERMISSION_DENIED` y no toca la base.
5. Las acciones sobre rutinas dejan un evento en `auditoria` con la hora del servidor (R01).
