# Guía de despliegue local en Android (APK)

Esta guía explica cómo conectar un APK de AUTOVIDA con el backend que se ejecuta en otro equipo de la misma red local. Está pensada para pruebas en una LAN, no para publicar la aplicación.

## Requisitos

- Equipo Linux con el repositorio, Docker y Flutter/Android SDK configurados.
- Teléfono o tableta Android conectado a la misma Wi-Fi o LAN que el equipo servidor.
- `adb` para instalar por USB, o un medio para copiar el APK al dispositivo.
- El archivo `src/backend/proyectFastAPI/.env` configurado con `DB_PASSWORD`.

## 1. Obtener la IPv4 del equipo servidor

En el equipo donde se ejecuta el backend, ejecuta:

```bash
ifconfig
```

Busca la interfaz Wi-Fi o Ethernet activa (`wlan0`, `wlp...`, `eth0`, `enp...`) y anota la dirección `inet`, por ejemplo `192.168.1.42`. No uses `127.0.0.1` ni una dirección de Docker que empiece por `172.`.

Si el comando no está instalado en Ubuntu/Debian:

```bash
sudo apt install net-tools
```

Como alternativa, `ip -4 addr` muestra las direcciones IPv4.

## 2. Arrancar y comprobar el backend

Desde la raíz del repositorio:

```bash
bash ./scripts/levantar_backend.sh
```

El lanzador arranca PostgreSQL y la API en el puerto `8000`. Uvicorn ya está configurado para escuchar en `0.0.0.0`, así que acepta conexiones por la interfaz local. PostgreSQL no necesita exponerse a la red.

Comprueba primero el backend en el propio equipo:

```bash
curl --fail http://127.0.0.1:8000/
```

Después, desde el móvil/tableta o desde otro equipo de la misma red, abre `http://192.168.1.42:8000/`, sustituyendo la dirección por la IPv4 obtenida antes. Debe aparecer una respuesta JSON con `errorCode: 0`.

Si no conecta, comprueba que ambos dispositivos están en la misma red, que la API sigue activa y que el firewall permite TCP/8000 desde la subred local. Con UFW, sustituye `192.168.1.0/24` por la subred que corresponda:

```bash
sudo ufw allow from 192.168.1.0/24 to any port 8000 proto tcp
```

No abras el puerto `5432` de PostgreSQL ni configures redirección de puertos del router para este despliegue local.

El backend obtiene su esquema y datos de prueba de los SQL al usar `--borrar`; el banco de tareas/pasos y el ajuste de accesibilidad se incluyen en esos scripts.

## 3. Compilar el APK de depuración

Desde la raíz del repositorio:

```bash
cd src/frontend
flutter pub get
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.1.42:8000
```

Cambia `192.168.1.42` por la IPv4 real del equipo servidor. `API_BASE_URL` se incorpora al compilar. Si se omite, la aplicación usa `127.0.0.1`, que desde el teléfono apunta al propio teléfono y no al equipo servidor.

El archivo generado está en:

```text
src/frontend/build/app/outputs/flutter-apk/app-debug.apk
```

Para instalarlo por USB, activa la depuración USB, conecta el dispositivo y ejecuta desde `src/frontend`:

```bash
adb devices
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

También puedes copiar `app-debug.apk` al dispositivo y abrirlo para instalarlo. Android podría pedir permiso para instalar aplicaciones desde esa fuente.

El manifiesto de depuración del proyecto permite HTTP. Usa este APK para probar en una red local de confianza.

## 4. APK de distribución

Para una versión de distribución, configura un servidor HTTPS y la firma de release antes de compilar:

```bash
cd src/frontend
flutter build apk --release --dart-define=API_BASE_URL=https://api.ejemplo.org
```

El manifiesto principal no permite HTTP sin cifrar en release. No habilites HTTP globalmente para distribuir la aplicación: las credenciales y los datos podrían viajar sin cifrado. La configuración Gradle actual usa la clave de depuración también para release; antes de distribuir, configúrala con la clave de firma de producción.

## Problemas frecuentes

- **La app no conecta:** confirma que `API_BASE_URL` contiene la IP LAN del servidor, no `localhost` ni `127.0.0.1`.
- **La IP del servidor cambió:** vuelve a compilar el APK con la dirección nueva. Puedes reservar la IP en el router para mantenerla estable.
- **El navegador del móvil conecta, pero la app web no:** CORS solo afecta al frontend web ejecutado en un navegador. Este APK nativo no requiere CORS.
- **Fuera de la red local no funciona:** este procedimiento solo sirve dentro de la LAN; no publica el backend en Internet.

Para detener la API, pulsa `Ctrl+C` en la terminal donde está ejecutándose. No uses `--borrar`: no hace falta para compilar y elimina los datos existentes.
