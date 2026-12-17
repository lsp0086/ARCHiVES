# ARCHiVES (Flutter) — association de fichiers et menu contextuel Windows.
#
#   powershell -ExecutionPolicy Bypass -File register_associations.ps1
#   powershell -ExecutionPolicy Bypass -File register_associations.ps1 -Uninstall
#
# Tout est écrit dans HKEY_CURRENT_USER : aucun droit administrateur, aucun
# changement pour les autres comptes ni pour l'association par défaut du système
# (« Ouvrir avec » propose ARCHiVES ; l'utilisateur peut la fixer définitivement).
#
# L'application accepte les chemins en argument, ainsi que --extract / --create,
# donc les entrées de menu se contentent de les passer.

param(
  [switch]$Uninstall,
  [string]$Exe = (Join-Path $PSScriptRoot "runner\Release\ARCHiVES.exe")
)

$ErrorActionPreference = "Stop"

$ProgId = "ARCHiVES.Archive"
$Exts = @("zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz2", "xz", "txz", "zst", "lz", "lzma", "cab", "cpio", "xar", "001")

function Remove-Tree([string]$Path) {
  # -LiteralPath : « * » fait partie du chemin (« Classes\*\shell\... »).
  if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
}

if ($Uninstall) {
  Remove-Tree "HKCU:\Software\Classes\$ProgId"
  foreach ($e in $Exts) {
    Remove-Tree "HKCU:\Software\Classes\SystemFileAssociations\.$e\shell\ARCHiVES.extract"
  }
  Remove-Tree "HKCU:\Software\Classes\*\shell\ARCHiVES.create"
  Remove-Tree "HKCU:\Software\Classes\Directory\shell\ARCHiVES.create"
  Write-Host "✓ Associations ARCHiVES retirées (HKEY_CURRENT_USER)."
  exit 0
}

if (-not (Test-Path $Exe)) {
  # Repli : chercher à côté du script puis dans dist\
  $candidates = @(
    (Join-Path $PSScriptRoot "ARCHiVES.exe"),
    (Join-Path $PSScriptRoot "..\dist\ARCHiVES\ARCHiVES.exe")
  ) | Where-Object { Test-Path $_ }
  if ($candidates.Count -eq 0) {
    Write-Error "ARCHiVES.exe introuvable. Passer -Exe <chemin> (buildé via : flutter build windows)."
    exit 1
  }
  $Exe = (Resolve-Path $candidates[0]).Path
}
$Exe = (Resolve-Path $Exe).Path

# 1) ProgID + commande d'ouverture
New-Item -Force -Path "HKCU:\Software\Classes\$ProgId\DefaultIcon" | Out-Null
Set-ItemProperty "HKCU:\Software\Classes\$ProgId" -Name "(default)" -Value "Archive ARCHiVES"
Set-ItemProperty "HKCU:\Software\Classes\$ProgId\DefaultIcon" -Name "(default)" -Value "`"$Exe`",0"
New-Item -Force -Path "HKCU:\Software\Classes\$ProgId\shell\open\command" | Out-Null
Set-ItemProperty "HKCU:\Software\Classes\$ProgId\shell\open\command" -Name "(default)" -Value "`"$Exe`" `"%1`""

# 2) « Ouvrir avec » pour les extensions d'archive (sans écraser le défaut)
foreach ($e in $Exts) {
  $k = "HKCU:\Software\Classes\.$e\OpenWithProgids"
  New-Item -Force -Path $k | Out-Null
  New-ItemProperty -Force -Path $k -Name $ProgId -PropertyType None -Value ([byte[]]@()) | Out-Null
}

# 3) Menu contextuel : « Extraire avec ARCHiVES » sur les archives
foreach ($e in $Exts) {
  $k = "HKCU:\Software\Classes\SystemFileAssociations\.$e\shell\ARCHiVES.extract\command"
  New-Item -Force -Path $k | Out-Null
  New-ItemProperty -Force -Path ($k -replace '\\command$', '') -Name "MUIVerb" -Value "Extraire avec ARCHiVES" | Out-Null
  New-ItemProperty -Force -Path ($k -replace '\\command$', '') -Name "Icon" -Value "`"$Exe`",0 | Out-Null
  Set-ItemProperty $k -Name "(default)" -Value "`"$Exe`" --extract `"%1`""
}

# 4) Menu contextuel : « Créer une ARCHiVE » sur n'importe quel fichier ou dossier
#    (« * » est un nom de clé littéral : -Name l'écrit tel quel.)
foreach ($base in @("*", "Directory")) {
  New-Item -Force -Path "HKCU:\Software\Classes" -Name "$base\shell\ARCHiVES.create\command" | Out-Null
  $root = "HKCU:\Software\Classes\$base\shell\ARCHiVES.create"
  New-ItemProperty -Force -Path $root -Name "MUIVerb" -Value "Créer une ARCHiVE avec ARCHiVES" | Out-Null
  New-ItemProperty -Force -Path $root -Name "Icon" -Value "`"$Exe`",0" | Out-Null
  Set-ItemProperty -Path "$root\command" -Name "(default)" -Value "`"$Exe`" --create `"%1`""
}

Write-Host "✓ Associations enregistrées pour : $Exe"
Write-Host "  Ouvrir avec + clic droit (archive : décompresser, fichier/dossier : compresser)."
Write-Host "  Clic droit multiple : Windows passera un seul chemin par lancement."
