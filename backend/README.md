# API Disponibilidad Guardias

## Probar localmente

```powershell
cd backend
npm install
npm run dev
```

La API queda en `http://localhost:8787`.

- `GET /health`
- `GET /api/guardias`
- `GET /api/instalaciones`
- `POST /api/importaciones/guardias` con campo multipart `archivo`
- `POST /api/importaciones/instalaciones` con campo multipart `archivo`
- `PATCH /api/guardias/:id`
- `PATCH /api/instalaciones/:id`

Este servidor local es para pruebas. Antes de producción hay que añadir validación del token de Microsoft Entra, HTTPS, roles de administrador y PostgreSQL en Contabo.
