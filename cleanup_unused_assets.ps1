# ==============================================================================
# THE LAST DEFENDER 3D — PEMBERSIH ASET AMAN (KARANTINA + RESIZE IKON + CACHE)
# Tutup Godot Editor terlebih dahulu sebelum menjalankan skrip ini!
# ==============================================================================

$ErrorActionPreference = "Stop"
$root = Get-Location
$quarantine = Join-Path $root "_karantina_hapus"
New-Item -ItemType Directory -Force -Path $quarantine | Out-Null

function Move-ToQuarantine {
    param([string]$RelPath)
    $candidates = @($RelPath, "$RelPath.import", "$RelPath.uid")
    foreach ($item in $candidates) {
        $src = Join-Path $root $item
        if (Test-Path -LiteralPath $src) {
            $dst = Join-Path $quarantine $item
            New-Item -ItemType Directory -Force -Path (Split-Path $dst -Parent) | Out-Null
            Move-Item -LiteralPath $src -Destination $dst -Force
            Write-Host "[KARANTINA] $item" -ForegroundColor Yellow
        }
    }
}

$unusedFiles = @(
    "scripts/mortar_targeting.gd",
    "perubahan-lokal.patch",
    "perubahan-staged.patch",
    "assets/icons/icon_lmg.png",
    "assets/icons/icon_minigun.png",
    "assets/icons/icon_bazooka.png",
    "assets/icons/icon_missile.png",
    "assets/icons/icon_mortar.png",
    "assets/icons/icon_pda.png",
    "assets/textures/ui/missile_clu_overlay.png",
    "assets/textures/weapons/ammo_box_m249.png",
    "assets/textures/weapons/ammo_belt_strip.png",
    "assets/textures/weapons/minigun_ammo_chute.png",
    "assets/textures/weapons/minigun_barrel_heat.png",
    "assets/textures/weapons/minigun_motor_housing.png",
    "assets/textures/weapons/minigun_motor_normal.png",
    "assets/textures/weapons/missile_clu_body.png",
    "assets/textures/weapons/missile_clu_screen.png",
    "assets/textures/weapons/missile_tube_body.png",
    "assets/textures/weapons/missile_tube_normal.png",
    "assets/textures/weapons/mortar_baseplate.png",
    "assets/textures/weapons/mortar_laser_beam.png",
    "assets/textures/weapons/mortar_target_ring.png",
    "assets/textures/weapons/mortar_tube_finned.png",
    "assets/textures/weapons/mortar_tube_normal.png",
    "assets/textures/weapons/pda_tactical_screen.png",
    "assets/textures/weapons/polymer_grip.png",
    "assets/textures/weapons/polymer_grip_normal.png",
    "assets/textures/weapons/cannon_armor_normal.png",
    "assets/textures/weapons/cannon_armor_shield.png",
    "assets/textures/weapons/cannon_barrel_worn.png",
    "assets/audio/m249_machine_gun.mp3",
    "assets/audio/lmg_01.wav",
    "assets/audio/lmg_02.wav",
    "assets/audio/lmg_03.wav",
    "assets/audio/minigun.mp3",
    "assets/audio/minigun_01.wav",
    "assets/audio/minigun_02.wav",
    "assets/audio/minigun_03.wav",
    "assets/audio/minigun_motor.wav",
    "assets/audio/mortar.mp3",
    "assets/audio/mortar_01.wav",
    "assets/audio/mortar_02.wav",
    "assets/audio/airstrike.wav",
    "assets/textures/terrain/asphalt_runway.png",
    "assets/textures/terrain/burlap_normal.png",
    "assets/textures/terrain/burlap_sandbag.png",
    "assets/textures/terrain/burlap_sandbag_gritty.png",
    "assets/textures/terrain/ground_field.png",
    "assets/textures/terrain/ground_macro.png",
    "assets/textures/terrain/hangar_metal.png",
    "assets/textures/terrain/mountain_rock.png",
    "assets/textures/terrain/silo_metal.png",
    "assets/textures/terrain/sky_clouds_day.png",
    "assets/textures/terrain/tarp_red_white.png",
    "assets/textures/terrain/wall_concrete_weathered.png",
    "assets/textures/vfx/explosion_heli_sheet.png"
)

Write-Host "`n=== LANGKAH 1: KARANTINA FILE TAK TERPAKAI ===" -ForegroundColor Cyan
foreach ($f in $unusedFiles) {
    Move-ToQuarantine $f
}

Write-Host "`n=== LANGKAH 2: KOMPRESI 5 IKON AMUNISI (22.58 MB -> <0.1 MB) ===" -ForegroundColor Cyan
Add-Type -AssemblyName System.Drawing
$ammoIcons = @(
    "assets/icons/ammo/flak88_he.png",
    "assets/icons/ammo/flak88_hesh.png",
    "assets/icons/ammo/flak88_heat.png",
    "assets/icons/ammo/flak88_ap.png",
    "assets/icons/ammo/flak88_apcr.png"
)
$backupIconDir = Join-Path $quarantine "backup_ammo_icons"
New-Item -ItemType Directory -Force -Path $backupIconDir | Out-Null

foreach ($relIcon in $ammoIcons) {
    $fullPath = Join-Path $root $relIcon
    if (Test-Path -LiteralPath $fullPath) {
        $origMB = [math]::Round((Get-Item $fullPath).Length / 1MB, 2)
        if ($origMB -gt 0.25) {
            Copy-Item -LiteralPath $fullPath -Destination (Join-Path $backupIconDir (Split-Path $fullPath -Leaf)) -Force
            $img = [System.Drawing.Image]::FromFile($fullPath)
            $bmp = New-Object System.Drawing.Bitmap(128, 128)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($img, 0, 0, 128, 128)
            $g.Dispose()
            $img.Dispose()
            $bmp.Save($fullPath, [System.Drawing.Imaging.ImageFormat]::Png)
            $bmp.Dispose()
            $newKB = [math]::Round((Get-Item $fullPath).Length / 1KB, 1)
            Write-Host "[RESIZE] $relIcon : $origMB MB -> $newKB KB" -ForegroundColor Green
        }
    }
}

Write-Host "`n=== LANGKAH 3: CACHE .godot ===" -ForegroundColor Cyan
$ansGodot = Read-Host "Hapus folder .godot sekarang agar dibangun ulang bersih? (y/n)"
if ($ansGodot -eq "y" -or $ansGodot -eq "Y") {
    $godotDir = Join-Path $root ".godot"
    if (Test-Path -LiteralPath $godotDir) {
        Remove-Item -LiteralPath $godotDir -Recurse -Force
        Write-Host "[OK] Folder .godot dihapus. Buka Godot Editor untuk reimport bersih." -ForegroundColor Green
    }
}

Write-Host "`n=== LANGKAH 4: OPTIMASI .git ===" -ForegroundColor Cyan
$ansGit = Read-Host "Jalankan 'git gc --aggressive --prune=now' untuk merampingkan .git? (y/n)"
if ($ansGit -eq "y" -or $ansGit -eq "Y") {
    git gc --aggressive --prune=now
    Write-Host "[OK] Optimasi .git selesai." -ForegroundColor Green
}

Write-Host "`nSelesai! Jika game berjalan lancar setelah dites, folder '_karantina_hapus' boleh dihapus permanen." -ForegroundColor Cyan
