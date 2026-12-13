# The Last Defender 3D (Godot 4 Project)

Proyek game 3D Bunker Defense FPS bergaya *The Last Defender* / *Beach Head 2000* untuk **PC (Keyboard & Mouse)**, dibangun dengan **Godot 4.2+ (GL Compatibility)**.

## Cara Membuka & Menjalankan
1. Ekstrak file `.zip` ini ke folder mana saja di PC kamu.
2. Buka **Godot Engine 4**.
3. Klik **Import**, pilih file `project.godot` di dalam folder `the_last_defender_godot4`.
4. Klik **Import & Edit**, lalu tekan **F5** untuk langsung bermain!

## Kontrol PC (Keyboard & Mouse)
- **Mouse** : Putar bidikan 360° (atas, bawah, kiri, kanan)
- **Klik Kiri / Spasi** : Menembak
- **Klik Kanan (Tahan)** : Zoom / Bidik presisi
- **Angka 1–8 / Scroll Mouse** : Ganti senjata
  - `[1]` **LMG** — Peluru tak terbatas, akurat untuk infanteri
  - `[2]` **Minigun** — Laju tembak super cepat, laras berputar
  - `[3]` **Cannon** — Meriam peluru peledak, ampuh untuk Tank & Jeep
  - `[4]` **Missile** — Rudal pencari target otomatis (*homing*), cocok untuk Helikopter & Tank
  - `[5]` **Mortar** — Artileri melengkung dengan ledakan area sangat luas
  - `[6]` **PDA Strike** — Memanggil 5 bom serangan udara beruntun di lokasi bidikan
  - `[7]` **Dual AA-Cannon** — Meriam ganda anti-udara dan baja
  - `[8]` **Flakvierling 38** — Meriam otomatis quad 20mm dengan peluru kinetik
- **Amunisi** : Satu pool total per senjata; tidak ada reload. Beli amunisi melalui toko TAB.
- **TAB / Q** : Buka Menu Grid Senjata & Toko (isi amunisi / perbaikan bunker pakai Koin)
- **ESC** : Pause / Menu Utama / Lanjutkan
- **F11** : Toggle fullscreen / windowed

## Struktur File
- `scenes/main.tscn` — Scene utama game
- `scripts/main.gd` — Pengendali wave musuh, koin, HP bunker, dan serangan udara
- `scripts/player_bunker.gd` — Kamera 360°, 8 viewmodel senjata, sway, recoil, continuous ammo pool, dan shell ejection
- `scripts/weapon_data.gd` — Daftar statistik seluruh senjata (mudah diubah-ubah)
- `scripts/enemy.gd` — AI 6 tipe musuh (Infanteri, Scout, Jeep, Tank, Boss, Helikopter)
- `scripts/projectile.gd` — Fisika proyektil, model roket bersirip, thruster, dan smoke trail
- `scripts/environment_builder.gd` — Pangkalan militer, PBR environment, radar, searchlight, dan perimeter wire
- `scripts/hud.gd` & `scripts/radar.gd` — HUD, menu senjata grid 4 kolom, dan Radar Minimap 360°
- `scripts/sfx_generator.gd` — Efek suara tembakan & ledakan prosedural
- `scripts/save_manager.gd` — Save/load koin, statistik, sensitivitas, dan upgrade ke `user://the_last_defender_save.json`
- `scripts/upgrade_manager.gd` — Upgrade permanen armor bunker dan damage senjata
- `scripts/day_night_manager.gd` — Siklus Day/Dusk/Night dengan perubahan pencahayaan, langit, dan fog
- `scripts/tactical_data.gd` — Briefing dan rekomendasi senjata berdasarkan tipe ancaman
- `scripts/asset_loader.gd` — Loader opsional model GLB dan audio eksternal, dengan fallback prosedural
- `scripts/vfx.gd` — Ledakan multi-layer, particle, scorch decal FIFO, impact, muzzle flash, dan wreck effects
- `scripts/pbr_materials.gd` — Material PBR procedural dengan cache dan external texture override
- `scripts/shell_pool.gd` — Pool selongsong peluru kuningan yang dipakai ulang

## Tips Pengembangan Lanjutan
- **Mengganti Model 3D:** Kamu bisa mengimpor file `.glb` atau `.gltf` (dari Kenney, Sketchfab, atau Blender) lalu mengganti fungsi `_build_*_visual()` di `scripts/enemy.gd` dan `_rebuild_weapon_viewmodel()` di `scripts/player_bunker.gd`.
- **Menyeimbangkan Game:** Ubah damage, harga amunisi, atau fire rate langsung di `scripts/weapon_data.gd`.


## Asset Eksternal (Opsional)
- Model musuh: `res://assets/models/enemies/infantry.glb`, `jeep.glb`, `tank.glb`, `helicopter.glb`.
- Model senjata: `res://assets/models/weapons/<weapon_id>.glb` (contoh `lmg.glb`).
- Audio: `res://assets/audio/<sound_id>.ogg`, `.wav`, atau `.mp3`.
- Jika file belum tersedia, game otomatis memakai model dan audio prosedural bawaan. Asset GLB sebaiknya menggunakan orientasi forward -Z dan pivot yang sesuai.

## Sistem Pengembangan Lanjutan
- Arsenal memiliki 8 senjata: LMG, Minigun, Cannon, Missile, Mortar, PDA Strike, Dual AA-Cannon, dan Flakvierling 38.
- Scout menjadi unit cepat yang mulai muncul pada wave berikutnya.
- Boss tank muncul setiap wave ke-5 dengan armor, HP, damage, reward, dan skor khusus.
- Siklus Day/Dusk/Night berlangsung otomatis (4 menit per siklus).
- Upgrade permanen memiliki 5 level: Bunker Armor (+15 max HP dan pengurangan damage) dan Weapon Damage (+8% damage per level). Semua senjata memakai continuous ammo pool tanpa sistem reload.
- Progres disimpan lokal pada perangkat pemain. Save berisi koin, high score, wave tertinggi, total kill, sensitivitas mouse, dan level upgrade.
- Menu TAB sekarang memuat 8 senjata, repair, refill ammo, dan 2 jalur upgrade.


## Rendering & Kualitas Grafis
- Renderer desktop menggunakan **Forward+**, MSAA 3D 4x, directional shadow 4096, dan shadow atlas 4096.
- WorldEnvironment memakai ACES Filmic, Bloom/Glow, SSAO, Volumetric Fog, dan directional shadow PSSM 4-split.
- Tekan **ESC** lalu pilih kualitas grafis **Low / Medium / High**. Low mematikan shadow, SSAO, Glow, dan Volumetric Fog; Medium memakai shadow, SSAO, dan Glow; High mengaktifkan seluruh efek.
- Siklus Day/Dusk/Night menyesuaikan pencahayaan, warna langit, dan kabut.

## PBR Texture Override
Letakkan tekstur opsional di `res://assets/textures/` dengan pola nama:
- `<material>_albedo.png`
- `<material>_roughness.png`
- `<material>_normal.png`

Material yang tersedia: `terrain`, `sandbag`, `gunmetal`, `tank_armor`, `asphalt`, `concrete`, dan `tinted_glass`. Jika file tekstur tidak ditemukan, generator memakai NoiseTexture2D + FastNoiseLite.
