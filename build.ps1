<#
.SYNOPSIS
  Construit "SMART BMS Patch" a partir de l'XAPK officiel SMART BMS 4.0.52.

.EXAMPLE
  .\build.ps1 -Xapk "C:\Downloads\SMART+BMS_4.0.52_APKPure.xapk"

.EXAMPLE
  .\build.ps1 -Xapk .\splits -Keystore .\moi.jks -KsAlias moi -KsPass motdepasse
#>
param(
    [Parameter(Mandatory = $true)][string]$Xapk,  # fichier .xapk, ou dossier contenant les split APK
    [string]$Keystore,                            # optionnel : keystore perso (sinon cle debug)
    [string]$KsAlias,
    [string]$KsPass
)

$ErrorActionPreference = 'Stop'
$root  = $PSScriptRoot
$tools = Join-Path $root 'tools'
$work  = Join-Path $root 'work'
$out   = Join-Path $root 'out'

$ExpectedVersion = '4.0.52'
$OrigPackage     = 'com.inuker.bluetooth.daliy'
$NewPackage      = 'com.inuker.bluetooth.daliy.patch'
$NewLabel        = 'SMART BMS Patch'

$jars = @{
    'apktool.jar'         = 'https://github.com/iBotPeaches/Apktool/releases/download/v3.0.3/apktool_3.0.3.jar'
    'APKEditor.jar'       = 'https://github.com/REAndroid/APKEditor/releases/download/V1.4.9/APKEditor-1.4.9.jar'
    'uber-apk-signer.jar' = 'https://github.com/patrickfav/uber-apk-signer/releases/download/v1.3.0/uber-apk-signer-1.3.0.jar'
}

function Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Run($exe, [string[]]$argv) {
    & $exe @argv
    if ($LASTEXITCODE -ne 0) { throw "Echec : $exe $($argv -join ' ')" }
}

foreach ($cmd in 'java', 'git') {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "$cmd introuvable dans le PATH" }
}

# 1. Outils
Step 'Outils'
New-Item -ItemType Directory -Force $tools | Out-Null
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
foreach ($name in $jars.Keys) {
    $dest = Join-Path $tools $name
    if (-not (Test-Path $dest)) {
        Write-Host "    telechargement $name"
        Invoke-WebRequest $jars[$name] -OutFile $dest
    }
}
$apktool   = Join-Path $tools 'apktool.jar'
$apkeditor = Join-Path $tools 'APKEditor.jar'
$signer    = Join-Path $tools 'uber-apk-signer.jar'

# 2. Extraction des split APK
Step 'Extraction des split APK'
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
$splits = Join-Path $work 'splits'
New-Item -ItemType Directory -Force $splits | Out-Null
if ((Get-Item $Xapk).PSIsContainer) {
    Copy-Item (Join-Path $Xapk '*.apk') $splits
} else {
    $zip = Join-Path $work 'xapk.zip'
    Copy-Item $Xapk $zip
    Expand-Archive $zip (Join-Path $work 'xapk')
    Copy-Item (Join-Path $work 'xapk\*.apk') $splits
}
if (-not (Get-ChildItem $splits -Filter *.apk)) { throw "Aucun APK trouve dans $Xapk" }

# 3. Fusion en un seul APK
Step 'Fusion des split APK'
$merged = Join-Path $work 'merged.apk'
Run 'java' @('-Xmx1g', '-jar', $apkeditor, 'm', '-i', $splits, '-o', $merged, '-f')

# 4. Decompilation
Step 'Decompilation (apktool)'
$src = Join-Path $work 'src'
Run 'java' @('-Xmx1g', '-jar', $apktool, 'd', '-f', '-o', $src, $merged)
$yml = Get-Content (Join-Path $src 'apktool.yml') -Raw
if ($yml -notmatch "versionName: $([regex]::Escape($ExpectedVersion))") {
    Write-Warning "Version differente de $ExpectedVersion : le patch smali risque de ne pas s'appliquer."
}

# 5. Patchs smali
Step 'Application des patchs smali'
Run 'git' @('-C', $src, 'apply', '-p1', '--whitespace=nowarn', (Join-Path $root 'patches\smali.diff'))

# 6. Patchs manifest
Step 'Modification du manifest'
$manifest = Join-Path $src 'AndroidManifest.xml'
$xml = [IO.File]::ReadAllText($manifest)
$edits = @(
    @("package=`"$OrigPackage`"",                                   "package=`"$NewPackage`""),
    @("android:authorities=`"$OrigPackage`"",                       "android:authorities=`"$NewPackage`""),
    @("android:authorities=`"$OrigPackage.firebaseinitprovider`"",  "android:authorities=`"$NewPackage.firebaseinitprovider`""),
    @('android:label="@string/app_name" android:name="com.aliyun.iot.ilop.demo.DemoApplication"',
      "android:label=`"$NewLabel`" android:name=`"com.aliyun.iot.ilop.demo.DemoApplication`""),
    @('<uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>',
      '<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>')
)
foreach ($e in $edits) {
    if (-not $xml.Contains($e[0])) { throw "Manifest : motif introuvable : $($e[0])" }
    $xml = $xml.Replace($e[0], $e[1])
}
[IO.File]::WriteAllText($manifest, $xml, (New-Object Text.UTF8Encoding $false))

# 7. Reconstruction
Step 'Reconstruction (apktool)'
$unsigned = Join-Path $work 'unsigned.apk'
Run 'java' @('-Xmx1g', '-jar', $apktool, 'b', $src, '-o', $unsigned)

# 8. Signature
Step 'Signature'
$signed = Join-Path $work 'signed'
$signArgs = @('-Xmx512m', '-jar', $signer, '-a', $unsigned, '-o', $signed, '--allowResign')
if ($Keystore) { $signArgs += @('--ks', $Keystore, '--ksAlias', $KsAlias, '--ksPass', $KsPass, '--ksKeyPass', $KsPass) }
Run 'java' $signArgs

New-Item -ItemType Directory -Force $out | Out-Null
$final = Join-Path $out "SMART-BMS-Patch-$ExpectedVersion.apk"
Move-Item -Force (Get-ChildItem $signed -Filter *.apk | Select-Object -First 1).FullName $final
Step "Termine : $final"
