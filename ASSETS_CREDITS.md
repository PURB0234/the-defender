# Asset credits — The Last Defender 3D

## Status integrasi
Belum ada model eksternal yang berhasil ditempatkan ke repository pada sesi integrasi ini. Semua slot model tetap menggunakan fallback prosedural. Tidak ada AABB, orientasi, animasi, atau muzzle offset yang diklaim telah diukur dari model yang belum tersedia.

## Sumber CC0 yang disiapkan
- Kenney — Blaster Kit: https://kenney.nl/assets/blaster-kit
  - ZIP resmi: https://kenney.nl/media/pages/assets/blaster-kit/261d80a716-1753959510/kenney_blaster-kit_2.1.zip
  - Lisensi: CC0. Kenney menyatakan aset boleh digunakan termasuk untuk proyek komersial; atribusi tidak diwajibkan. Info: https://kenney.nl/support
- Quaternius — Ultimate Guns Pack: https://quaternius.com/packs/ultimategun.html
  - Halaman menyatakan CC0; format yang ditawarkan FBX, OBJ, Blend (bukan GLB siap pakai).
- Quaternius — Ultimate Modular Men Pack: https://quaternius.com/packs/ultimatemodularcharacters.html
  - Halaman menyatakan CC0, 11 karakter dan 24 animasi.

## Pengambilan aset
Jalankan python tools/download_assets.py dari root repository. Script mencoba mengunduh Kenney Blaster Kit, memeriksa integritas ZIP, menyalin hanya GLB yang cocok dengan nama slot, memvalidasi magic bytes glTF, dan mencatat node/animasi/bounds accessor ke tools/asset_inspection.json. Script tidak mengarang file yang tidak ditemukan.

## Slot model
- Weapons: lmg, minigun, cannon, bazooka, missile, mortar, pda.
- Enemies: infantry, paratrooper, jeep, tank, helicopter, boss_jet, boss_tank.
- Props: sandbag, watchtower, hangar, crate, explosive_barrel, supply_crate.

Simpan License.txt dari setiap paket yang diunduh manual. Verifikasi lisensi pack pada halaman sumber dan di dalam arsip sebelum redistribusi.
