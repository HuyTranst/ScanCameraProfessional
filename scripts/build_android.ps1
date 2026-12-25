$ErrorActionPreference = "Stop"
$env:PATH = "C:\flutter\bin;$env:PATH"
$env:ANDROID_HOME = "C:\Users\Windows\AppData\Local\Android\Sdk"

Push-Location "D:\ScanCamera_Pro\source"
flutter pub get
flutter build apk --debug
flutter build apk --release
Pop-Location

Copy-Item "D:\ScanCamera_Pro\source\build\app\outputs\flutter-apk\app-release.apk" "D:\ScanCamera_Pro\Build\ScanCameraProfessional.apk" -Force
Write-Host "Build completed: D:\ScanCamera_Pro\Build\ScanCameraProfessional.apk"
