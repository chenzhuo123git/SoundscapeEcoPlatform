$ErrorActionPreference='Stop'
$project=Split-Path -Parent $PSScriptRoot
$freeMB=(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024
if($freeMB -lt 4200){throw "可用内存不足 4.2 GB，停止构建：$([math]::Round($freeMB)) MB"}
if(Get-Process -Name 'qemu-system-x86_64-headless' -ErrorAction SilentlyContinue){throw '检测到模拟器进程，停止构建'}
$env:JAVA_HOME='E:\Android Studio\jbr'
$env:ANDROID_HOME='E:\Android\Sdk'
Set-Location -LiteralPath $project
& 'C:\Users\youandyourself\.gradle\wrapper\dists\gradle-9.6.1-bin\4ticwg1pgcbps2hj28r8so764\gradle-9.6.1\bin\gradle.bat' :app:assembleDebug :app:assembleDebugAndroidTest --offline --no-daemon
exit $LASTEXITCODE

