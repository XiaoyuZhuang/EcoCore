param([switch]$Unsigned)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-Location $PSScriptRoot
$sdk = $env:ANDROID_SDK_ROOT
if (!$sdk) { $sdk = $env:ANDROID_HOME }
if (!$sdk) { throw 'Set ANDROID_SDK_ROOT to the Android SDK directory.' }
if (!$env:JAVA_HOME) { throw 'Set JAVA_HOME to the JDK directory.' }
$jdk = Join-Path $env:JAVA_HOME 'bin'
$bt = Join-Path $sdk 'build-tools/35.0.0'
$lib = Join-Path $sdk 'platforms/android-35/android.jar'
$repo = Split-Path -Parent $PSScriptRoot
$artifacts = New-Item -ItemType Directory -Path (Join-Path $repo 'dist') -Force
$version = ([xml](Get-Content -LiteralPath AndroidManifest.xml -Raw)).manifest.GetAttribute('versionName', 'http://schemas.android.com/apk/res/android')
$dest = Join-Path $artifacts.FullName "EcoCore-$version.apk"
$zig = if ($env:ECOCORE_ZIG) { $env:ECOCORE_ZIG } else { 'zig.exe' }
& $zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra '-Wl,-z,max-page-size=16384' pressure.c -o assets/eco-pressure
& $zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra '-Wl,-z,max-page-size=16384' monitor.c -o assets/eco-monitor
& $zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra '-Wl,-z,max-page-size=16384' health.c -o assets/eco-health
python.exe prepare.py
node.exe --check check.js
$b=New-Item -ItemType Directory -Path (Join-Path $artifacts.FullName ('build-'+[guid]::NewGuid().ToString('N')))
& "$bt\aapt2.exe" compile --dir res -o "$b/res.zip"
& "$bt\aapt2.exe" link -o "$b/app.apk" -I $lib --manifest AndroidManifest.xml -A assets "$b/res.zip"
& "$jdk\javac.exe" -encoding UTF-8 --release 11 -classpath $lib -d "$b/classes" MainActivity.java ReleaseVersion.java UpdateCheck.java BrightnessPolicy.java BrightnessWorker.java DarkService.java DarkWorker.java DarkLists.java RenderScale.java ScaleBatch.java ScaleSwitch.java ScalePolicy.java AppSearch.java
$classes=(Get-ChildItem "$b/classes" -Recurse -Filter '*.class').FullName
& "$jdk\java.exe" -cp "$bt\lib\d8.jar" com.android.tools.r8.D8 --lib $lib --min-api 29 --output $b.FullName $classes
& "$jdk\jar.exe" uf "$b/app.apk" -C $b.FullName classes.dex
python.exe normalize.py "$b/app.apk"
& "$bt\zipalign.exe" -f -p 4 "$b/app.apk" "$b/align.apk"
if($Unsigned){
 $unsignedPath=Join-Path $artifacts.FullName "EcoCore-$version-unsigned.apk"
 Copy-Item -LiteralPath "$b/align.apk" -Destination $unsignedPath -Force
 Write-Output $unsignedPath
 return
}
$signingDir=New-Item -ItemType Directory -Path (Join-Path $repo 'signing') -Force
$store=Join-Path $signingDir.FullName 'EcoCore.p12'
$secret="$store.dpapi"
if(!(Test-Path $store)){
 if(Test-Path $secret){throw 'Signing key missing'}
 $env:ECO_SIGN=[Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
 ConvertTo-SecureString -String $env:ECO_SIGN -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -LiteralPath $secret
 & "$jdk\keytool.exe" -genkeypair -keyalg RSA -keysize 3072 -alias ecocore -keystore $store -storetype PKCS12 -storepass:env ECO_SIGN -validity 11000 -dname 'CN=xyzhuang, OU=EcoCore'
}else{
 $env:ECO_SIGN=ConvertFrom-SecureString (ConvertTo-SecureString (Get-Content -Raw $secret).Trim()) -AsPlainText
}
try{
 & "$jdk\java.exe" -jar "$bt\lib\apksigner.jar" sign --ks $store --ks-key-alias ecocore --ks-pass env:ECO_SIGN --v4-signing-enabled false --out $dest "$b/align.apk"
}finally{Remove-Item Env:ECO_SIGN}
& "$jdk\java.exe" -jar "$bt\lib\apksigner.jar" verify --verbose --print-certs $dest
& "$bt\aapt2.exe" dump badging $dest | Select-String 'package:|launchable-activity|uses-permission'
