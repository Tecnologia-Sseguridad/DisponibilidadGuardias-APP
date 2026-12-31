# Despliegue de Disponibilidad Guardias en Contabo

Este documento deja el procedimiento para mover el backend y la base de datos actual a un VPS de Contabo, publicar la API con HTTPS y conectar la aplicación Flutter para Android y Web.

## 1. Qué se va a desplegar

- Backend Node.js ubicado en `backend/`.
- Base SQLite actual del backend, incluyendo guardias, instalaciones, coordenadas, asignaciones y estados.
- API pública detrás de Nginx.
- HTTPS mediante Let's Encrypt.
- Proceso Node administrado por PM2.
- App Flutter apuntando a la API pública en vez de `localhost`.

La base de datos no se recrea desde cero: se copia el archivo SQLite existente y se verifica antes de iniciar el servidor.

## 2. Antes de comenzar

Necesitas:

- VPS Contabo con Ubuntu 22.04 o 24.04.
- Dominio o subdominio, por ejemplo `api.tudominio.cl`.
- Acceso SSH al VPS.
- Este repositorio actualizado en Git.
- Una copia local del archivo SQLite actual.

En el PC, desde la carpeta del proyecto:

```powershell
Get-ChildItem backend -Recurse -File | Where-Object { $_.Extension -in '.sqlite','.db' }
```

Identifica el archivo de base de datos que usa el backend. Antes de copiarlo, detén el backend local y haz una copia:

```powershell
Copy-Item backend\guardias.sqlite backend\guardias.sqlite.backup
```

Si el archivo tiene otro nombre, reemplaza la ruta por la correcta. No borres la copia de respaldo hasta comprobar la API en producción.

## 3. Preparar el VPS

Conéctate por SSH:

```bash
ssh root@IP_DEL_VPS
```

Actualiza el sistema e instala Node, Git, Nginx y herramientas básicas:

```bash
apt update && apt upgrade -y
apt install -y git nginx sqlite3 curl unzip
curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt install -y nodejs
npm install -g pm2
```

Crea un usuario para la aplicación:

```bash
adduser disponibilidad
usermod -aG sudo disponibilidad
mkdir -p /var/www/disponibilidadguardias
chown -R disponibilidad:disponibilidad /var/www/disponibilidadguardias
```

## 4. Copiar el proyecto y la base de datos

Como usuario de aplicación:

```bash
su - disponibilidad
cd /var/www/disponibilidadguardias
git clone URL_DEL_REPOSITORIO.git app
cd app/backend
npm ci --omit=dev
```

No dependas solamente del repositorio para la base de datos si contiene datos operativos. Copia el respaldo desde el PC al VPS con PowerShell:

```powershell
scp .\backend\guardias.sqlite.backup disponibilidad@IP_DEL_VPS:/var/www/disponibilidadguardias/app/backend/guardias.sqlite
```

Si el backend usa otro nombre de archivo, conserva exactamente el nombre esperado por `backend/src/server.js`.

Verifica que SQLite abra correctamente:

```bash
cd /var/www/disponibilidadguardias/app/backend
sqlite3 guardias.sqlite "PRAGMA integrity_check;"
```

El resultado esperado es `ok`.

Comprueba las cantidades antes de iniciar:

```bash
sqlite3 guardias.sqlite "SELECT COUNT(*) FROM guardias;"
sqlite3 guardias.sqlite "SELECT COUNT(*) FROM instalaciones;"
```

Anota esos números y compáralos con la aplicación local.

## 5. Variables de entorno

Crea un archivo local del servidor. No lo subas a Git:

```bash
cd /var/www/disponibilidadguardias/app/backend
nano .env
```

Contenido base:

```env
PORT=8787
NODE_ENV=production
```

Si en el futuro se agregan secretos, claves o credenciales, deben vivir únicamente en `.env` del servidor.

## 6. Iniciar el backend con PM2

```bash
cd /var/www/disponibilidadguardias/app/backend
pm2 start src/server.js --name disponibilidad-api
pm2 save
pm2 startup
```

Ejecuta el comando que PM2 muestre al final para activar el inicio automático después de reiniciar el VPS.

Prueba localmente en el servidor:

```bash
curl http://127.0.0.1:8787/health
pm2 status
pm2 logs disponibilidad-api --lines 100
```

La API debe responder sin errores y mostrar la base de datos cargada.

## 7. Configurar el dominio y HTTPS

Apunta el registro DNS `api.tudominio.cl` a la IP del VPS. Espera a que se propague y verifica:

```bash
getent hosts api.tudominio.cl
```

Crea la configuración de Nginx:

```bash
nano /etc/nginx/sites-available/disponibilidad-api
```

```nginx
server {
    listen 80;
    server_name api.tudominio.cl;

    location / {
        proxy_pass http://127.0.0.1:8787;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

Activa el sitio y HTTPS:

```bash
ln -s /etc/nginx/sites-available/disponibilidad-api /etc/nginx/sites-enabled/disponibilidad-api
nginx -t
systemctl reload nginx
apt install -y certbot python3-certbot-nginx
certbot --nginx -d api.tudominio.cl
```

Prueba desde cualquier equipo:

```bash
curl https://api.tudominio.cl/health
```

## 8. Conectar Flutter a la API pública

En `lib/main.dart`, reemplaza la selección de `localhost` por una URL de producción. Es recomendable mantener ambas:

```dart
const productionApiBase = 'https://api.tudominio.cl';

String get apiBase {
  if (kReleaseMode) return productionApiBase;
  return _localApiBase;
}
```

Todas las llamadas HTTP de la app deben usar `apiBase`, no una URL fija `localhost:8787`.

Para Web, registra en Microsoft Entra la URL real de la aplicación, por ejemplo:

```text
https://app.tudominio.cl/
```

Para Android, conserva el redirect URI `msauth://...` que ya está configurado y verifica que el paquete y el hash de firma coincidan con la compilación instalada.

## 9. Compilar y publicar la app

Web:

```powershell
flutter clean
flutter pub get
flutter build web --release
```

Publica el contenido de `build/web/` en el hosting web configurado para `app.tudominio.cl`.

Android:

```powershell
flutter build apk --release
```

Instala el APK en un dispositivo de prueba y confirma login, mapa, administración, importación y cierre de sesión.

## 10. Verificación funcional obligatoria

Después del despliegue verifica:

1. Login Microsoft en Web y Android.
2. Carga del mapa y sus instalaciones.
3. Filtros de mapa sin afectar administración.
4. Conteos de guardias e instalaciones iguales a SQLite.
5. Detalle de guardia, teléfono y botón de llamada.
6. Radio: solo guardias asignados a la instalación seleccionada y dentro del rango.
7. Descarga e importación de plantilla Excel.
8. Detección de nuevos, actualizados y duplicados.
9. Geocodificación y coordenadas.
10. Eliminación/desactivación y actualización inmediata de los conteos.
11. Cierre de sesión local sin cerrar la cuenta Microsoft de otras aplicaciones.

## 11. Respaldo y mantenimiento de la base

Realiza respaldos periódicos en el servidor:

```bash
mkdir -p /var/backups/disponibilidadguardias
sqlite3 /var/www/disponibilidadguardias/app/backend/guardias.sqlite ".backup '/var/backups/disponibilidadguardias/guardias-$(date +%F-%H%M).sqlite'"
```

Conserva varias copias y descarga al menos una copia fuera del VPS. Antes de actualizar el backend:

```bash
pm2 stop disponibilidad-api
sqlite3 /var/www/disponibilidadguardias/app/backend/guardias.sqlite ".backup '/var/backups/disponibilidadguardias/pre-deploy-$(date +%F-%H%M).sqlite'"
cd /var/www/disponibilidadguardias/app
git pull
cd backend && npm ci --omit=dev
pm2 restart disponibilidad-api
```

## 12. Archivos que no deben subirse a Git

El `.gitignore` debe excluir:

```gitignore
backend/node_modules/
backend/.env
*.sqlite-wal
*.sqlite-shm
*.log
build/
.dart_tool/
```

La base `guardias.sqlite` puede mantenerse en Git temporalmente si necesitas llevar los datos iniciales a otro PC, pero para producción es preferible transferirla de forma segura y mantener respaldos independientes. Nunca subas tokens, contraseñas, certificados privados ni archivos `.env`.

## Resultado esperado

Al terminar, Contabo será la fuente central de datos. La app Web y Android consultarán la misma API y la misma SQLite, por lo que las importaciones, ediciones, eliminaciones, coordenadas, filtros y conteos quedarán sincronizados para todos los usuarios autorizados.
