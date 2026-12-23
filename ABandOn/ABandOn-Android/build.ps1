param(
    [string]$SdkRoot = $env:ANDROID_HOME,
    [string]$JdkRoot = $env:JAVA_HOME
)

$ErrorActionPreference = 'Stop'

function Invoke-Tool($Tool, [string[]]$Arguments) {
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool failed (exit $LASTEXITCODE)" }
}

if (-not $SdkRoot) { $SdkRoot = Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
if (-not $JdkRoot) {
    $line = java -XshowSettings:properties -version 2>&1 | Select-String '^\s*java.home = ' | Select-Object -First 1
    if (-not $line) { throw 'Set JAVA_HOME to a JDK 17 installation.' }
    $JdkRoot = ($line.Line -split ' = ', 2)[1].Trim()
}

$tools = Join-Path $SdkRoot 'build-tools/35.0.0'
$androidJar = Join-Path $SdkRoot 'platforms/android-35/android.jar'
$java = Join-Path $JdkRoot 'bin/java.exe'
$javac = Join-Path $JdkRoot 'bin/javac.exe'
$keytool = Join-Path $JdkRoot 'bin/keytool.exe'
foreach ($required in @($androidJar, "$tools/aapt2.exe", "$tools/zipalign.exe", "$tools/lib/d8.jar", "$tools/lib/apksigner.jar", $javac, $keytool)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "Missing build dependency: $required" }
}

$shared = Join-Path $PSScriptRoot '../ABandOn-iPad/ABandOn.swiftpm'
$work = Join-Path ([IO.Path]::GetTempPath()) ('abandon-apk-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path "$work/classes", "$work/dex", "$work/res/drawable" | Out-Null
Copy-Item -LiteralPath "$shared/Assets.xcassets/AppIcon.appiconset/icon.png" -Destination "$work/res/drawable/app_icon.png"

Invoke-Tool "$tools/aapt2.exe" @('compile', '--dir', "$work/res", '-o', "$work/resources.zip")
Invoke-Tool "$tools/aapt2.exe" @('link', '-I', $androidJar, '--manifest', "$PSScriptRoot/AndroidManifest.xml",
    '-A', "$shared/web", '-o', "$work/unsigned.apk", "$work/resources.zip")

$sources = @(Get-ChildItem -LiteralPath "$PSScriptRoot/src" -Recurse -Filter '*.java' | ForEach-Object FullName)
Invoke-Tool $javac (@('-encoding', 'UTF-8', '--release', '8', '-classpath', $androidJar, '-d', "$work/classes") + $sources)
$classes = @(Get-ChildItem -LiteralPath "$work/classes" -Recurse -Filter '*.class' | ForEach-Object FullName)
Invoke-Tool $java (@('-cp', "$tools/lib/d8.jar", 'com.android.tools.r8.D8', '--min-api', '26',
    '--lib', $androidJar, '--output', "$work/dex") + $classes)

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open("$work/unsigned.apk", [IO.Compression.ZipArchiveMode]::Update)
try {
    # aapt2 on Windows can emit backslashes in nested asset paths.
    # AssetManager opens these resources using forward slashes.
    $windowsAssets = @($archive.Entries | Where-Object {
        $_.FullName.StartsWith('assets/') -and $_.FullName.Contains([char]92)
    })
    foreach ($entry in $windowsAssets) {
        $asset = $archive.CreateEntry($entry.FullName.Replace([char]92, [char]47))
        $inputStream = $entry.Open()
        try {
            $outputStream = $asset.Open()
            try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
        } finally {
            $inputStream.Dispose()
        }
        $entry.Delete()
    }
    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, "$work/dex/classes.dex", 'classes.dex') | Out-Null
} finally {
    $archive.Dispose()
}
Invoke-Tool "$tools/zipalign.exe" @('-f', '4', "$work/unsigned.apk", "$work/aligned.apk")

$keyDir = Join-Path $PSScriptRoot '.signing'
$key = Join-Path $keyDir 'debug.keystore'
if (-not (Test-Path -LiteralPath $key)) {
    New-Item -ItemType Directory -Path $keyDir -Force | Out-Null
    Invoke-Tool $keytool @('-genkeypair', '-keystore', $key, '-storepass', 'android', '-keypass', 'android',
        '-alias', 'androiddebugkey', '-dname', 'CN=Android Debug,O=Android,C=US', '-keyalg', 'RSA',
        '-keysize', '2048', '-validity', '10000')
}

$apk = Join-Path $PSScriptRoot 'ABandOn-Android-1.0.apk'
Invoke-Tool $java @('-jar', "$tools/lib/apksigner.jar", 'sign', '--ks', $key, '--ks-pass', 'pass:android',
    '--ks-key-alias', 'androiddebugkey', '--out', "$work/signed.apk", "$work/aligned.apk")
Invoke-Tool $java @('-jar', "$tools/lib/apksigner.jar", 'verify', '--verbose', "$work/signed.apk")
Invoke-Tool "$tools/zipalign.exe" @('-c', '4', "$work/signed.apk")
Copy-Item -LiteralPath "$work/signed.apk" -Destination $apk -Force
Get-Item -LiteralPath $apk
