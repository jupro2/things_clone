# One-click Slim Release APK build script for Things Local
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$env:JAVA_HOME = 'D:\dev\jdk-21'
$env:ANDROID_HOME = 'D:\dev\android-sdk'
$env:ANDROID_SDK_ROOT = 'D:\dev\android-sdk'
$env:GRADLE_USER_HOME = 'D:\dev\gradle'

& 'D:\weapon\flutter\flutter\bin\flutter.bat' build apk --release --split-per-abi --obfuscate --split-debug-info=build/debug-info @args
