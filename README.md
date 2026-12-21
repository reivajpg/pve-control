# PVE Control (`com.miapp.pvecontrol`)

Aplicación cliente Flutter (Material 3) diseñada desde cero para administrar clústeres y nodos **Proxmox VE** mediante la documentación pública de su API REST oficial (`/api2/json`).

## Funcionalidades incluidas

1. **Gestión de servidores y autenticación segura**
   - Soporte para múltiples servidores Proxmox VE con credenciales cifradas (`flutter_secure_storage` / `EncryptedSharedPreferences`).
   - **API Token** (`Authorization: PVEAPIToken=<user>@<realm>!<tokenid>=<secret>`).
   - **Usuario / Contraseña + TOTP (2FA)** (`POST /access/ticket`, `Cookie: PVEAuthCookie=...`, `CSRFPreventionToken` en mutaciones y soporte para `tfa-challenge` de Proxmox VE 7/8+).
   - Opción por servidor para permitir certificados TLS autofirmados y botón de prueba de conexión (`/version`).

2. **Panel de Clúster, Nodos y Métricas RRD**
   - Resumen global del clúster (nombre, quórum, nodos en línea, VMs/LXC activas, CPU, RAM y disco raíz).
   - Auto-actualización periódica (cada 10 s) activable/pausable desde la barra superior.
   - Vista detallada por nodo (`/nodes/{node}/status`), acciones de reinicio/apagado del nodo y gráficas históricas RRD (`/nodes/{node}/rrddata`) de CPU y RAM para `1h`, `24h`, `7d`, `30d` y `1a`.

3. **Gestión de VMs (QEMU) y Contenedores (LXC)**
   - Listado unificado (`/cluster/resources?type=vm`) con búsqueda y filtros por tipo (VM/LXC), estado y plantillas.
   - Control de energía con confirmación de seguridad (`start`, `shutdown`, `reboot`, `stop`, `reset`, `suspend`, `resume`) y gráficas RRD por invitado.
   - **Hardware y opciones** (`/config` y `/resize`): edición de núcleos y RAM, switches de `onboot` y `protection`, listado de discos (con ampliación en caliente) e interfaces de red.
   - **Snapshots** (`/snapshot`): listado, creación (con opción de incluir RAM `vmstate` en QEMU), restauración (*rollback*) y eliminación.

## Estructura del proyecto

```text
pve_control/
├── android/
│   └── app/
│       ├── build.gradle.kts
│       └── src/main/
│           ├── AndroidManifest.xml
│           └── kotlin/com/miapp/pvecontrol/MainActivity.kt
├── assets/icon/pve_control_icon.svg
├── lib/
│   ├── main.dart
│   ├── core/
│   │   ├── models/server_profile.dart
│   │   ├── network/{pve_api_client.dart, pve_api_exception.dart, pve_auth_ticket.dart}
│   │   ├── theme/app_theme.dart
│   │   ├── utils/formatters.dart
│   │   └── widgets/metric_bar.dart
│   └── features/
│       ├── servers/{data, presentation, providers}
│       ├── home/home_shell_page.dart
│       ├── cluster/{data, models, presentation, providers}
│       └── guests/{data, models, presentation, providers}
└── test/pve_api_and_models_test.dart
```

## Compilación automática con GitHub Actions

El repositorio incluye [`.github/workflows/android-build.yml`](.github/workflows/android-build.yml), que ejecuta automáticamente en cada `push` a `main`, *Pull Request*, etiqueta `v*` o disparo manual (`workflow_dispatch`):

1. Configura JDK 17 y Flutter `3.29.3`.
2. Genera automáticamente el wrapper de Gradle y recursos base de Android si no están presentes, además de renderizar los iconos `mipmap-*` desde `assets/icon/pve_control_icon.svg`.
3. Ejecuta `flutter analyze` y `flutter test`.
4. Compila el APK universal (`app-release.apk`) y el APK optimizado ARM64 (`app-arm64-v8a-release.apk`) y los publica en **Actions → Artifacts** (30 días).
5. Al publicar un tag como `v1.0.0`, crea automáticamente una **GitHub Release** con los APKs adjuntos.

## Subir a tu cuenta de GitHub

Crea un repositorio vacío en GitHub (por ejemplo `pve-control`) y ejecuta:

```bash
cd pve_control
git remote add origin https://github.com/<TU_USUARIO>/pve-control.git
git push -u origin main
```

Para generar además tu primera **Release** con los APKs descargables:

```bash
git tag v1.0.0
git push origin v1.0.0
```

## Compilación local (opcional)

En un entorno con **Flutter SDK (>=3.24)** y **Android SDK**:

```bash
cd pve_control
flutter pub get
flutter test
flutter analyze
flutter build apk --release
```
