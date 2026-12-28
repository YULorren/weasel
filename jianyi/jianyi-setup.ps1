param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Install', 'Restore')]
    [string]$Action,
    [string]$UserDir = '',
    [string]$BackupRoot = ''
)

$ErrorActionPreference = 'Stop'

function Get-RimeUserDir {
    $key = 'HKCU:\Software\Rime\Weasel'
    try {
        $value = (Get-ItemProperty -LiteralPath $key -Name 'RimeUserDir' -ErrorAction Stop).RimeUserDir
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            return $value
        }
    } catch {
    }
    return (Join-Path $env:APPDATA 'Rime')
}

$userDir = if ($UserDir) { $UserDir } else { Get-RimeUserDir }
$target = Join-Path $userDir 'default.custom.yaml'
$backupRoot = if ($BackupRoot) { $BackupRoot } else { Join-Path $env:LOCALAPPDATA 'Jianyi\backup' }
$configBackupDir = Join-Path $backupRoot 'rime-config-before-jianyi'
$defaultBackup = Join-Path $backupRoot 'default.custom.yaml.before-jianyi'
$manifestPath = Join-Path $backupRoot 'manifest.json'
$template = Join-Path $PSScriptRoot 'default.custom.yaml'

if ($Action -eq 'Install') {
    if (-not (Test-Path -LiteralPath $template -PathType Leaf)) {
        throw "Missing profile template: $template"
    }
    New-Item -ItemType Directory -Path $userDir -Force | Out-Null
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null

    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        New-Item -ItemType Directory -Path $configBackupDir -Force | Out-Null
        Get-ChildItem -LiteralPath $userDir -File -Filter '*.yaml' -ErrorAction SilentlyContinue |
            Copy-Item -Destination $configBackupDir -Force
        $hadDefault = Test-Path -LiteralPath $target -PathType Leaf
        if ($hadDefault) {
            Copy-Item -LiteralPath $target -Destination $defaultBackup -Force
        }
        $manifest = [ordered]@{
            user_dir = $userDir
            had_default_custom = $hadDefault
            backed_up_at = (Get-Date).ToString('o')
        }
        $manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    }

    Copy-Item -LiteralPath $template -Destination $target -Force
    exit 0
}

if ($Action -eq 'Restore') {
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        exit 0
    }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $restoredUserDir = $userDir
    if ($manifest.user_dir) {
        $restoredUserDir = [string]$manifest.user_dir
        $target = Join-Path $restoredUserDir 'default.custom.yaml'
    }
    if ($manifest.had_default_custom) {
        if (Test-Path -LiteralPath $defaultBackup -PathType Leaf) {
            Copy-Item -LiteralPath $defaultBackup -Destination $target -Force
        }
    } else {
        Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
    }
    $buildDir = Join-Path $restoredUserDir 'build'
    if (Test-Path -LiteralPath $buildDir -PathType Container) {
        Get-ChildItem -LiteralPath $buildDir -File -Filter 'jianyi.*' -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $buildDir 'default.yaml') -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $defaultBackup -Force -ErrorAction SilentlyContinue
    exit 0
}
