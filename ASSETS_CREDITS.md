# Asset credits — The Last Defender 3D

## Status repository (29 November 2026)

### 2D icons
Kesembilan PNG berikut sudah berada di `res://assets/icons/`. Delapan ikon saat ini digunakan pada HUD/menu; `icon_bazooka.png` disimpan untuk slot bazooka jika senjata itu ditambahkan:
- `icon_lmg.png`, `icon_minigun.png`, `icon_cannon.png`, `icon_bazooka.png`
- `icon_missile.png`, `icon_mortar.png`, `icon_pda.png`
- `icon_repair.png`, `icon_ammo.png`

Ikon disediakan oleh pemilik proyek. Tidak ada lisensi pihak ketiga yang diklaim untuk file tersebut.

Catatan kecocokan: `weapon_data.gd` saat ini memakai `shotgun` pada tombol 7, bukan `bazooka`. Karena itu `icon_bazooka.png` tidak dipaksakan tampil sebagai ikon shotgun; kartu shotgun memakai fallback teks. Jika slot 7 memang harus menjadi bazooka, data senjata dan logika viewmodel perlu diubah secara terpisah.

### Model 3D
**Belum ada file GLB/glTF eksternal yang berhasil diunduh dan dimasukkan ke repository pada sesi ini.** Semua slot model di bawah masih menggunakan fallback prosedural sampai aset nyata tersedia. Nilai target ukuran dalam `model_calibration.gd` adalah target awal generik, bukan hasil pengukuran model eksternal.

| Kategori | Slot | Status |
|---|---|---|
| Weapons | lmg, minigun, cannon, bazooka, missile, mortar, pda | Fallback prosedural |
| Enemies | infantry, paratrooper, jeep, tank, helicopter, boss_jet, boss_tank | Fallback prosedural |
| Props | sandbag, watchtower, hangar, crate, explosive_barrel, supply_crate | Fallback prosedural |

Hook integrasi sudah disiapkan:
- `asset_loader.gd` mencari `.glb` lalu `.gltf`, melakukan AABB fit, mencoba mengatur collision, membuat marker muzzle, mencari animasi, dan memutar komponen bernama rotor/blade/prop.
- `environment_builder.gd` mencoba model sandbag, watchtower, hangar, crate, supply crate, dan explosive barrel; fallback prosedural tetap aktif jika model tidak ditemukan.
- `enemy.gd` mencoba infantry/paratrooper, jeep, tank/boss tank, dan helicopter. Slot boss jet belum dipakai karena belum ada tipe musuh jet di gameplay.

## Sumber CC0 yang diverifikasi melalui halaman sumber

- Kenney — Blaster Kit: https://kenney.nl/assets/blaster-kit
  - Lisensi: Creative Commons CC0.
  - Halaman resmi menyebut 40 file/model dan fitur variasi/animasi.
- Quaternius — Ultimate Guns Pack: https://quaternius.com/packs/ultimategun.html
  - Lisensi: CC0.
  - Format yang dicantumkan: FBX, OBJ, Blend; bukan GLB siap pakai.
- Quaternius — Ultimate Modular Men Pack: https://quaternius.com/packs/ultimatemodularcharacters.html
  - Lisensi: CC0.
  - Halaman mencantumkan 11 karakter dan 24 animasi; format termasuk glTF.

## Pengambilan aset

Jalankan dari root repository:

```bash
python tools/download_assets.py
```

Script mencoba mengambil Kenney Blaster Kit, memeriksa integritas ZIP, mencari kandidat GLB/glTF berdasarkan nama, menyalin dependency eksternal glTF, memvalidasi header GLB, serta membuat `tools/asset_inspection.json` berisi nama node, animasi, dan accessor bounds yang ditemukan.

Script hanya dapat mengisi slot yang benar-benar cocok dengan nama aset dalam paket tersebut. Slot yang tidak ditemukan akan tetap berstatus fallback. ZIP disimpan di direktori sementara dan dihapus otomatis setelah proses selesai.

Simpan file lisensi asli dari setiap paket tambahan yang diunduh manual. Jangan mengklaim slot sebagai terpasang sebelum file benar-benar ada dan lolos inspeksi.


### Terrain PBR (fase grafis lingkungan)

- Percobaan pengambilan paket 1K ambientCG dilakukan untuk Grass 001, tetapi pengambilan arsip ZIP tidak berhasil dari lingkungan kerja saat ini.
- Belum ada tekstur CC0 eksternal yang diklaim sudah terpasang di repository.
- Sebagai fallback, `scripts/texture_baker.gd` membuat map albedo, normal, dan roughness prosedural 1024×1024 untuk rumput, tanah, batu, dan aspal. Hasil disimpan di cache lokal `user://terrain_texture_cache/`, bukan sebagai file sumber yang di-commit.
- AmbientCG menyediakan aset dengan lisensi CC0 1.0 Universal; halaman sumber Grass 001: https://ambientcg.com/view?id=Grass001.
