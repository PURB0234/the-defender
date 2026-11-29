# The Last Defender 3D (Godot 4 Project)

Proyek game 3D Bunker Defense FPS bergaya *The Last Defender* / *Beach Head 2000* untuk **PC (Keyboard & Mouse)**, dibangun dengan **Godot 4 (4.2 / 4.3 / 4.4+)**.

## Cara Membuka & Menjalankan
1. Ekstrak file `.zip` ini ke folder mana saja di PC kamu.
2. Buka **Godot Engine 4**.
3. Klik **Import**, pilih file `project.godot` di dalam folder `the_last_defender_godot4`.
4. Klik **Import & Edit**, lalu tekan **F5** untuk langsung bermain!

## Kontrol PC (Keyboard & Mouse)
- **Mouse** : Putar bidikan 360° (atas, bawah, kiri, kanan)
- **Klik Kiri / Spasi** : Menembak
- **Klik Kanan (Tahan)** : Zoom / Bidik presisi
- **Angka 1–6 / Scroll Mouse** : Ganti senjata
  - `[1]` **LMG** — Peluru tak terbatas, akurat untuk infanteri
  - `[2]` **Minigun** — Laju tembak super cepat, laras berputar
  - `[3]` **Cannon** — Meriam peluru peledak, ampuh untuk Tank & Jeep
  - `[4]` **Missile** — Rudal pencari target otomatis (*homing*), cocok untuk Helikopter & Tank
  - `[5]` **Mortar** — Artileri melengkung dengan ledakan area sangat luas
  - `[6]` **PDA Strike** — Memanggil 5 bom serangan udara beruntun di lokasi bidikan
- **R** : Reload peluru
- **TAB / Q** : Buka Menu Grid Senjata & Toko (isi amunisi / perbaikan bunker pakai Koin)
- **ESC** : Pause / Keluar dari menu

## Struktur File
- `scenes/main.tscn` — Scene utama game
- `scripts/main.gd` — Pengendali wave musuh, koin, HP bunker, dan serangan udara
- `scripts/player_bunker.gd` — Kamera 360°, sistem 6 senjata, recoil, dan viewmodel 3D
- `scripts/weapon_data.gd` — Daftar statistik seluruh senjata (mudah diubah-ubah)
- `scripts/enemy.gd` — AI 4 jenis musuh (Infanteri, Jeep, Tank, Helikopter)
- `scripts/projectile.gd` — Fisika peluru meriam, mortir, dan rudal *homing*
- `scripts/environment_builder.gd` — Pangkalan militer 360°, bunker karung pasir, menara, hanggar, dan gunung
- `scripts/hud.gd` & `scripts/radar.gd` — HUD, menu senjata grid 2x4, dan Radar Minimap 360°
- `scripts/sfx_generator.gd` — Efek suara tembakan & ledakan prosedural
- `scripts/vfx.gd` — Efek ledakan, tracer peluru, dan asap roket

## Tips Pengembangan Lanjutan
- **Mengganti Model 3D:** Kamu bisa mengimpor file `.glb` atau `.gltf` (dari Kenney, Sketchfab, atau Blender) lalu mengganti fungsi `_build_*_visual()` di `scripts/enemy.gd` dan `_rebuild_weapon_viewmodel()` di `scripts/player_bunker.gd`.
- **Menyeimbangkan Game:** Ubah damage, harga amunisi, atau fire rate langsung di `scripts/weapon_data.gd`.
