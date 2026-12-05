# trackit_mobile2

TrackIt renders its mobile screens in Flutter and reads account and group data from the TrackIt website API.

## Run on an Android phone over USB

Start the backend in a separate PowerShell terminal from the mobile project folder. Leave it running while using the app.

```powershell
cd ..\trackit
$env:NEXTAUTH_URL = 'http://127.0.0.1:3000'
npm.cmd run dev -- --webpack --hostname 127.0.0.1 --port 3000
```

In the mobile project terminal, with one Android phone connected, run

```powershell
& "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" reverse tcp:3000 tcp:3000
& "$env:USERPROFILE\flutter\bin\flutter.bat" run -d 7XS8HIB67TVC89U8 --dart-define=TRACKIT_URL=http://127.0.0.1:3000
```

Press **r** in the Flutter terminal for hot reload. For another phone, substitute its device ID. After registering the app with Google and configuring its OAuth clients, add `--dart-define=TRACKIT_GOOGLE_ENABLED=true` to enable Google sign-in.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
