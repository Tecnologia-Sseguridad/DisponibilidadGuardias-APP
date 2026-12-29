# Configuración Microsoft Entra ID

Completar estos valores desde **Registros de aplicaciones → Información general**.

## App móvil Flutter

```text
TENANT_ID=81ac587f-660b-4838-84b1-f8e2378e330b
MOBILE_CLIENT_ID=6aeaef6d-58ae-4195-8acf-1102a4ed37ba
ANDROID_PACKAGE=com.sseguridad.disponibilidadguardias
REDIRECT_URI=msauth://com.sseguridad.disponibilidadguardias/ooqUXYGla0txzeAPkhq9GelQXQU%3D

```

## API del backend

```text
API_CLIENT_ID=6913647d-821b-4033-b5f6-14a9b947286d
API_IDENTIFIER_URI=api://6913647d-821b-4033-b5f6-14a9b947286d
API_SCOPE=api://6913647d-821b-4033-b5f6-14a9b947286d/access_as_user
```

## Datos de acceso

```text
AUTHORITY=https://login.microsoftonline.com/81ac587f-660b-4838-84b1-f8e2378e330b
```

## No guardar aquí

- Client secrets.
- Contraseñas.
- Certificados privados.
- Tokens de acceso.

La app Flutter usará `TENANT_ID`, `MOBILE_CLIENT_ID` y `API_SCOPE`.
El backend usará `TENANT_ID`, `API_CLIENT_ID` y validará el token recibido.
