# Urban Byte Flutter app

Single Flutter application following the approved Stacked architecture reference.

## Setup
```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:4000/api/v1
```

For a physical Android device, set `API_BASE_URL` to the backend host reachable over your LAN. For production, provide the HTTPS API URL through `--dart-define`.

## Implemented
- Stacked `BaseViewModel` login flow.
- Email/phone + password login against `POST /auth/login`.
- Access and refresh tokens stored using `flutter_secure_storage`.
- Initial role-based landing workspace with permission-aware module entry points.
- Live dashboard metrics from `GET /dashboard/summary`: today's orders, open orders, completed orders, pending payments and paid revenue.

The dashboard summary is branch-aware and applies backend order visibility permissions. Delivery-specific assigned-run metrics, report date filters and financial profit/expense analytics are not included yet.

Refresh-on-401, logout UI, generated Stacked routes, complete role dashboards and business workflows are upcoming milestones.


## Web and Windows desktop builds

### Web / installable desktop PWA

For a same-origin deployment, place the Flutter web files and reverse-proxy /api/ to the backend on the same HTTPS host. The app then resolves its API to /api/v1 automatically:

```powershell
flutter build web --release
```

If the API uses a separate host, provide its full HTTPS URL at build time:

```powershell
flutter build web --release --dart-define=API_BASE_URL=https://api.YOUR_DOMAIN/api/v1
```

Deploy the contents of build/web/ to an HTTPS static host. Add the exact frontend origin to backend APP_ORIGIN (comma-separated if multiple origins are used). In Edge or Chrome, use Install app to install the PWA on Windows.

### Windows executable

On Windows with Visual Studio's Desktop development with C++ workload:

```powershell
flutter build windows --release --dart-define=API_BASE_URL=https://api.YOUR_DOMAIN/api/v1
```

The output bundle is build/windows/x64/runner/Release/; distribute the entire folder, not only the EXE. The executable is branded UrbanByte.exe.

### Platform differences

- The Windows/native build uses the configured backend URL. If no override is supplied, it retains the LAN development endpoint; set an HTTPS API_BASE_URL for production.
- Web with no override uses the current site's /api/v1 path and therefore requires a same-origin reverse proxy.
- Use HTTPS for production web storage, PWA installation and browser GPS.
- Web browsers cannot access raw TCP printer sockets or paired classic Bluetooth printers. Use the existing windows-printer-bridge/ service on the PC connected to the printer; it consumes server print jobs.
- Browser rider GPS works only while the browser grants location access and does not replace Android foreground/background tracking.
- Never put API credentials, JWT secrets or printer-bridge tokens in the Flutter build.
