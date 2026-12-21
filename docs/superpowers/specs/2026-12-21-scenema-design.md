# Spesifikasi Desain — Scenema (Film Notes App)

> **Status:** Disetujui Safin (2026-12-21)  
> **Tanggal:** 2026-12-21  
> **Target:** Android (Flutter), *offline-first* + Backup & Restore Google Drive pribadi  
> **Repository:** `https://github.com/SafinNurImantoro/FilmNotesApp` (`main`)

---

## 1. Ringkasan & Latar Belakang (Intent & Why)

- **Nama Aplikasi:** `Scenema` (*Your Personal Cinema Journal — Watch. Write. Remember.*) — **[Usulan Agen]**, dapat diubah kapan saja (alternatif di mockup lain: *Notepad Film*).
- **Pengguna & Masalah Utama (Keputusan Safin):** Aplikasi ini dibuat atas permintaan teman Safin yang terbiasa mencatat film/tontonan beserta rating di aplikasi Notes bawaan HP. Masalah utamanya adalah HP pengguna tersebut kadang **reset sendiri**, sehingga seluruh catatan lokal yang sudah dikumpulkan ikut hilang.
- **Solusi:** Aplikasi jurnal tontonan pribadi Android berbasis **Flutter** yang **offline-first** untuk pemakaian sehari-hari tanpa wajib login, namun dilengkapi **Backup & Restore ke Google Drive pribadi** (serta fallback Export/Import file `.zip` lokal) sehingga seluruh daftar tontonan, rating, poster, dan catatan bisa dipulihkan utuh setelah HP mengalami reset.

---

## 2. Goals, Non-Goals, & Anti-Goals

### Goals
- **Offline-first penuh sehari-hari:** Membuka aplikasi, melihat katalog, mencari & memfilter koleksi, menambah tontonan secara manual, memberi rating, menulis catatan, dan melihat statistik wajib berjalan 100% tanpa internet dan tanpa wajib login.
- **Tahan reset HP (Backup & Restore):** Mendukung auto-backup & manual backup/restore ke Google Drive pribadi (`appDataFolder`) dengan fallback Export/Import arsip `.zip` lokal agar data tidak pernah hilang ketika HP reset.
- **Input Hybrid (TMDB + Manual):** Saat online, pengguna bisa mencari Film atau Series/Drakor/Anime lewat TMDB sehingga poster, backdrop, tahun, genre, durasi, dan sinopsis otomatis terisi dan disimpan lokal. Saat offline atau judul tidak ditemukan, pengguna tetap bisa menginput manual.
- **Visual sinematik mobile:** Mengadaptasi tema gelap *obsidian-purple* dari 3 gambar referensi ke pengalaman mobile Android yang nyaman satu tangan.
- **Ringan di perangkat:** Arsitektur bebas *code generation* (`build_runner`) agar hemat RAM/CPU saat pengembangan di laptop maupun saat aplikasi berjalan di HP.

### Non-Goals (v1)
- Platform iOS, Web, dan Desktop (fokus Android saja).
- Sinkronisasi cloud *real-time* multi-perangkat, backend server sendiri, akun email/password, atau fitur sosial.
- Checklist progres per-episode atau per-season untuk series (cukup 3 status tontonan sederhana).
- Sisip gambar atau hyperlink *inline* di dalam editor *My Notes*.
- Publikasi ke Google Play Store (distribusi berupa APK pribadi; Google OAuth berjalan di mode *Testing* dengan email pengguna terdaftar di *Test Users*).

### Anti-Goals
- Memaksa pengguna login Google atau terhubung ke internet untuk memakai aplikasi.
- Kehilangan data akibat proses *Restore* yang gagal atau terputus di tengah jalan (Restore wajib *atomic* dengan validasi & *rollback* otomatis).
- Form tambah manual yang bertele-tele (hanya **Judul** yang wajib diisi; seluruh kolom lain opsional).
- Memaksakan layout desktop ke layar HP (sidebar permanen atau grid 5 kolom yang sempit).

---

## 3. Batasan & Lingkungan Pengembangan (Constraints)

- **Platform target:** Android (`minSdk 23`, `targetSdk` mengikuti default terbaru Flutter SDK) **[Usulan Agen]**.
- **Identitas aplikasi & signing:** `applicationId` dikunci ke `com.safin.scenema` (disiapkan otomatis saat Milestone 1). Release *keystore* dibuat lokal menggunakan `keytool` dan **wajib disimpan/di-backup oleh Safin** (karena ganti keystore di APK berikutnya akan memaksa uninstall, menghapus data lokal, dan memutus Google OAuth).
- **Pembagian setup (Permintaan Safin):**
  - **Otomatis disiapkan di lokal/repo:** `applicationId` (`com.safin.scenema`), pembuatan Android release *keystore* (`keytool`), file `key.properties` & `secrets.json` (keduanya masuk `.gitignore`), template `secrets.example.json`, serta ekstraksi SHA-1 debug & release yang siap salin.
  - **Langkah singkat di akun pribadi Safin (dibantu panduan langkah demi langkah):** mendaftar/menyalin *TMDB API Key* gratis di `themoviedb.org`, serta membuat project Google Cloud Console, mengaktifkan **Google Drive API**, menempel SHA-1 debug & release, dan mendaftarkan email Safin & teman di *OAuth Consent Screen → Test Users*.
- **Kondisi environment lokal saat ini:**
  - Android SDK terdeteksi di `C:\Users\Acer\AppData\Local\Android\Sdk`.
  - JDK 17 terdeteksi di `C:\Program Files\Eclipse Adoptium\jdk-17.0.17.10-hotspot\bin\java.exe`.
  - Git `2.49.0.windows.1` terpasang dan repo lokal sudah terhubung ke `origin`.
  - **Flutter SDK** belum terdeteksi di `PATH` — perlu dipasang/diatur di Milestone 1.
- **Konfigurasi Secret & OAuth (Keputusan teknis — [Usulan Agen]):**
  - API key TMDB disimpan di `secrets.json` (masuk `.gitignore`) dan diinjeksi saat build/run via `--dart-define-from-file=secrets.json`. Repo hanya menyimpan template `secrets.example.json`.
  - Google OAuth Android Client ID dikonfigurasi di Google Cloud Console menggunakan SHA-1 *keystore* debug & release, dengan **Google Drive API** diaktifkan dan email Safin serta teman ditambahkan ke *OAuth Consent Screen → Test Users* (tanpa biaya/kartu kredit).
  - **Konsekuensi mode *Testing* Google OAuth:** *refresh token* dapat kedaluwarsa setelah ~7 hari. Jika *silent sign-in* gagal karena token kedaluwarsa, aplikasi tetap berfungsi normal secara offline dan menampilkan indikator non-intrusif di tab *Settings* untuk menghubungkan ulang akun dalam 1 tap.

---

## 4. Pendekatan Arsitektur (Approaches)

| Opsi | Ringkasan Teknis | Trade-off | Status |
| :--- | :--- | :--- | :--- |
| **Pendekatan 1** | **`sqflite` + `flutter_riverpod` (tanpa codegen) + 1 Pipeline Backup `.zip`** | Build paling cepat & ringan di laptop (tanpa `build_runner`), SQL murni sangat cepat untuk filter multi-kriteria dan agregasi *Stats*, dan 1 format `.zip` dipakai bersama untuk Google Drive maupun backup lokal. Kekurangan: query & migrasi SQLite ditulis manual. | **DIPILIH (Keputusan Safin)** |
| Pendekatan 2 | `Drift` + `Riverpod` (dengan `build_runner`) + Backup `.zip` | Type-safe ketat dan stream tabel otomatis reaktif; namun setiap perubahan skema/provider membutuhkan `build_runner` yang lebih berat di RAM/CPU dan memperlambat iterasi. | Tidak dipilih |
| Pendekatan 3 | `Hive CE` + `Riverpod` + Backup JSON & Poster `.zip` | Setup awal cepat tanpa SQL; namun filter multi-kriteria dan agregasi *Stats* harus dihitung di memori Dart serta relasi tag/genre kurang rapi. | Tidak dipilih |

**Keputusan Pendekatan 1:** Seluruh fitur lokal, TMDB, catatan, dan backup/restore berjalan di atas `sqflite` + `flutter_riverpod` (manual providers) dengan 1 format arsip `.zip` tunggal.

---

## 5. Desain Data & Penyimpanan Lokal (`sqflite`)

- **Lokasi database:** `<appDocDir>/scenema.db` (`schemaVersion = 1`).
- **Lokasi gambar lokal:** `<appDocDir>/posters/` **[Usulan Agen]**
  - Gambar poster & backdrop (baik unduhan TMDB maupun pilihan galeri HP) disimpan sebagai `<entry_id>_poster.jpg` dan `<entry_id>_backdrop.jpg`.
  - Saat menyimpan gambar dari galeri/unduhan, gambar di-resize & dikompresi (maks lebar `600px` untuk poster, `1000px` untuk backdrop, kualitas JPEG ~80%) agar arsip backup Google Drive tetap ringan.
  - **Aturan Path Relatif:** Kolom `poster_path` dan `backdrop_path` hanya menyimpan **nama file relatif** (contoh: `a1b2c3_poster.jpg`), bukan *path* absolut, agar seluruh gambar tetap tampil setelah *restore* di perangkat yang habis reset atau berbeda direktori internal.

### Skema Tabel

#### `media_entries`
| Kolom | Tipe SQLite | Aturan / Keterangan |
| :--- | :--- | :--- |
| `id` | `TEXT PRIMARY KEY` | UUID v4 |
| `tmdb_id` | `INTEGER NULL` | ID TMDB jika berasal dari pencarian TMDB |
| `media_type` | `TEXT NOT NULL` | `'movie'` atau `'series'` |
| `title` | `TEXT NOT NULL` | Judul utama (wajib diisi) |
| `original_title` | `TEXT NULL` | Judul asli dari TMDB (opsional) |
| `release_year` | `INTEGER NULL` | Tahun rilis (opsional) |
| `runtime_minutes` | `INTEGER NULL` | Durasi film (menit) atau rata-rata durasi episode untuk series (opsional) |
| `synopsis` | `TEXT NULL` | Ringkasan cerita (opsional) |
| `poster_path` | `TEXT NULL` | Nama file relatif di `posters/` |
| `backdrop_path` | `TEXT NULL` | Nama file relatif di `posters/` |
| `tmdb_rating` | `REAL NULL` | Rating publik TMDB sebagai info tambahan (opsional) |
| `user_rating` | `REAL NULL` | Rating pribadi **`0.5`–`10.0` kelipatan `0.5`** (nullable jika belum dirating) |
| `watch_status` | `TEXT NOT NULL DEFAULT 'watched'` | `'want_to_watch'` \| `'watching'` \| `'watched'` |
| `is_favorite` | `INTEGER NOT NULL DEFAULT 0` | `0` atau `1` (Bookmark/Favorit) |
| `watched_date` | `TEXT NULL` | Format `YYYY-MM-DD`; otomatis terisi tanggal hari ini saat status `'watched'` jika kosong (bisa diubah/dikosongkan), dipakai grafik bulanan *Stats* **[Usulan Agen]** |
| `notes_delta_json` | `TEXT NULL` | Format Delta JSON dari `flutter_quill` |
| `notes_plain_text` | `TEXT NULL` | Teks polos hasil ekstraksi Delta untuk pencarian cepat di SQLite **[Usulan Agen]** |
| `notes_updated_at` | `INTEGER NULL` | Epoch ms untuk label *Last edited* |
| `created_at` | `INTEGER NOT NULL` | Epoch ms |
| `updated_at` | `INTEGER NOT NULL` | Epoch ms |

**Index:**
- `idx_entries_status` pada `(watch_status)`
- `idx_entries_type` pada `(media_type)`
- `idx_entries_favorite` pada `(is_favorite)`
- `idx_entries_watched_date` pada `(watched_date)`
- Unique partial index `idx_entries_tmdb_unique` pada `(tmdb_id, media_type) WHERE tmdb_id IS NOT NULL`

#### `tags`
| Kolom | Tipe SQLite | Aturan / Keterangan |
| :--- | :--- | :--- |
| `id` | `INTEGER PRIMARY KEY AUTOINCREMENT` | ID tag |
| `name` | `TEXT NOT NULL UNIQUE COLLATE NOCASE` | Nama genre/tag (unik tanpa membedakan huruf besar/kecil) |
| `is_default` | `INTEGER NOT NULL DEFAULT 0` | Penanda tag bawaan seed awal |

- **Seed awal [Usulan Agen]:** `Action`, `Drama`, `Comedy`, `Horror`, `Thriller`, `Sci-Fi`, `Fantasy`, `Romance`, `Animation`, `Documentary`, `K-Drama`, `Anime`, `K-Pop`.
- **Aturan seed & edit tag [Usulan Agen]:** Seed hanya dijalankan **satu kali** saat database pertama kali dibuat (`onCreate`), bukan setiap aplikasi dibuka. Semua tag (termasuk tag bawaan) dapat diubah namanya atau dihapus di *Settings → Kelola Tag* tanpa muncul kembali otomatis.

#### `entry_tags`
| Kolom | Tipe SQLite | Aturan / Keterangan |
| :--- | :--- | :--- |
| `entry_id` | `TEXT NOT NULL` | `REFERENCES media_entries(id) ON DELETE CASCADE` |
| `tag_id` | `INTEGER NOT NULL` | `REFERENCES tags(id) ON DELETE CASCADE` |
| — | `PRIMARY KEY (entry_id, tag_id)` | Relasi many-to-many |

*(Aktifkan `PRAGMA foreign_keys = ON;` setiap kali membuka koneksi database agar cascade delete bekerja.)*

---

## 6. Arsitektur Backup & Restore (Google Drive + Lokal `.zip`)

### Format Arsip Tunggal (`scenema_backup.zip`)
1. `manifest.json`:
   ```json
   {
     "schema_version": 1,
     "app_version": "1.0.0",
     "created_at_ms": 1766328000000,
     "entry_count": 42
   }
   ```
2. `scenema.db`: snapshot konsisten yang dibuat menggunakan SQLite `VACUUM INTO` (atau *WAL checkpoint* penuh sebelum menyalin file) agar bebas file `-wal`/`-shm` yang rawan korup **[Usulan Agen]**.
3. `posters/*`: hanya file gambar yang aktif direferensikan oleh kolom `poster_path` dan `backdrop_path` pada `media_entries`. Gambar yatim akibat entri dihapus tidak ikut dibundel dan dapat dibersihkan otomatis saat membuat backup.

### Integrasi Google Drive (`appDataFolder`)
- **Keputusan Safin:** Backup & restore otomatis terhubung ke Google Drive pribadi pengguna tanpa server pihak ketiga.
- **Implementasi teknis [Usulan Agen]:**
  - Paket `google_sign_in` + `googleapis` dengan scope `https://www.googleapis.com/auth/drive.appdata`.
  - Menyimpan **1 file utama** `scenema_backup_latest.zip` **ditambah 1 salinan pengaman versi sebelumnya** `scenema_backup_prev.zip` di `appDataFolder` (sebelum menimpa backup lama, versi lama digeser ke `prev` agar selalu ada titik pemulihan kedua bila arsip terbaru bermasalah).
  - Metadata `entry_count` dan `created_at_ms` disimpan pada `appProperties` file Drive agar aplikasi bisa mengecek info backup terakhir dengan cepat tanpa mengunduh seluruh `.zip`.
- **Aturan Anti-Timpa / Rekonsiliasi Konflik [Usulan Agen]:**
  - Saat menghubungkan akun Google Drive (di Onboarding maupun di Settings) atau beralih akun, **auto-backup tidak langsung menimpa Drive**. Aplikasi wajib mengecek metadata `scenema_backup_latest.zip` terlebih dahulu:
    - Bila DB lokal kosong (`0` entri) dan backup Drive tersedia → tawarkan **1-tap Restore dari Drive**.
    - Bila DB lokal **berisi data** dan backup Drive **juga tersedia** → tampilkan dialog pilihan eksplisit: **Pulihkan dari Drive** (timpa lokal), **Simpan Data Lokal ke Drive** (cadangkan lokal, versi Drive lama geser ke `prev`), atau **Batal** (jangan hubungkan dulu).
    - Bila backup Drive belum ada → langsung unggah backup pertama dari data lokal (jika ada).
  - Setelah pengguna menjalankan **Import `.zip` lokal**, tampilkan opsi singkat apakah langsung mencadangkan hasil import ke Drive atau menunda backup otomatis sampai pengguna menekan *Backup Sekarang*.
- **Alur Auto-Backup & Hemat Kuota [Usulan Agen]:**
  - Aktif secara default setelah pengguna menghubungkan Google Drive (bisa dimatikan lewat toggle di *Settings*).
  - **Hanya lewat Wi-Fi** secara default (`Wi-Fi Only` ON, dapat dimatikan di *Settings* jika pengguna ingin backup pakai data seluler).
  - Untuk mencegah pemborosan kuota/baterai akibat mengunggah ulang seluruh `.zip` (termasuk poster) terlalu sering saat mengetik catatan, auto-backup memakai **debounce 30 detik** setelah perubahan dan **jeda minimal 5 menit** antar unggahan otomatis (sementara tombol **Backup Sekarang** tetap selalu bisa ditekan kapan saja tanpa batas). Jika aplikasi berpindah ke background (`AppLifecycleState.paused`) saat masih ada perubahan *pending*, aplikasi menandai antrean dan mencoba mengunggah ulang saat aplikasi dibuka kembali / jaringan Wi-Fi tersedia.
  - Berjalan *non-blocking*; jika gagal atau offline, status ditandai *pending backup*.

### Alur Restore Aman (Atomic + Rollback) — **[Usulan Agen]**
Prosedur ini wajib dipakai baik untuk Restore dari **Google Drive** maupun Import **`.zip` lokal**:
1. Unduh (atau salin dari picker) file `.zip` ke direktori sementara `<tempDir>/restore_staging/`.
2. Ekstrak dan validasi:
   - `manifest.json` valid dan `schema_version <= supportedVersion`.
   - `scenema.db` tersedia dan lolos `PRAGMA integrity_check` dengan hasil `ok`.
3. Tampilkan dialog konfirmasi berisi tanggal backup, jumlah tontonan, serta peringatan bahwa data lokal akan diganti *(dilewati hanya jika database lokal kosong saat onboarding setelah reset)*.
4. Tutup koneksi `sqflite` yang sedang aktif.
5. Pindahkan `scenema.db` dan folder `posters/` lama ke `<tempDir>/rollback_backup/`.
6. Pindahkan `scenema.db` dan `posters/` hasil ekstrak ke `<appDocDir>/`.
7. Buka ulang `sqflite` (jalankan migrasi skema bila `schema_version` dari backup lebih lama) dan muat ulang seluruh state/provider Riverpod.
8. Jika terjadi kegagalan pada langkah 5–7, otomatis kembalikan isi `<tempDir>/rollback_backup/` ke `<appDocDir>/`, buka ulang database lama, dan tampilkan pesan error yang jelas.
9. Setelah sukses, bersihkan direktori staging dan rollback sementara.

### Fallback Lokal (100% Offline)
- **Export `.zip`:** Membuat arsip dengan builder yang sama lalu membuka *Android Share Sheet* (`share_plus`) atau simpan ke lokasi pilihan agar bisa dikirim ke Telegram/WhatsApp/file manager.
- **Import `.zip`:** Memilih file via `file_picker` lalu melewati alur Restore Aman yang sama persis.

---

## 7. Integrasi TMDB (Hybrid Auto-Fill + Manual)

- **Keputusan Safin:** Pencarian & pengisian otomatis via TMDB untuk **Film** dan **Series/Drakor/Anime**, disertai fallback input manual kapan pun dibutuhkan.
- **Endpoint TMDB v3:**
  - Pencarian: `GET /search/multi` (filter hasil hanya `media_type` bernilai `'movie'` atau `'tv'`).
  - Detail: `GET /movie/{id}` atau `GET /tv/{id}` untuk mengambil durasi, genre, sinopsis, poster, backdrop, dan rating TMDB.
- **Aturan Detail [Usulan Agen]:**
  - Permintaan awal mengikuti bahasa aktif aplikasi (`language=id-ID` untuk Bahasa Indonesia, `language=en-US` untuk English); bila `overview` kosong, otomatis lakukan fallback mengambil `overview` dari `en-US`.
  - Debounce input pencarian `400ms`.
  - **Deteksi duplikat:** Bila `(tmdb_id, media_type)` sudah tersimpan di database lokal, tampilkan badge *"Sudah ada di koleksi"* dengan aksi langsung membuka halaman detail entri tersebut.
  - **Cache gambar lokal:** Unduh poster ukuran `w500` dan backdrop ukuran `w780` lalu simpan ke `<appDocDir>/posters/`. Jika pengunduhan gambar gagal di tengah jalan, entri tetap berhasil disimpan tanpa error fatal.
  - **Mapping genre otomatis (tanpa duplikasi bahasa) [Usulan Agen]:** Pencocokan genre dari TMDB dilakukan berdasarkan **numeric `genre_id` TMDB** (bukan teks nama dari response `id-ID`) ke daftar tag kanonik berbahasa Inggris (contoh: `28 → Action`, `35 → Comedy`, `27 → Horror`, `878 → Sci-Fi`, `10765 → Sci-Fi`, `16 → Animation`, `99 → Documentary`, dll.). Hal ini mencegah duplikasi seperti `Action` + `Aksi` sementara sinopsis (`overview`) tetap memakai bahasa Indonesia dengan fallback `en-US`. Khusus `tv` dengan negara asal `KR` dapat ditambahkan tag `K-Drama`, dan `Animation` dengan negara asal `JP` dapat ditambahkan tag `Anime`. Tag yang belum ada di tabel `tags` baru dibuat secara otomatis.
- **Input Manual (Online maupun Offline):**
  - Hanya **Judul** yang wajib diisi; tipe (`Film`/`Series`), status, rating pribadi, tanggal nonton, tahun, durasi, genre/tag, sinopsis, dan poster (pilih dari galeri via `image_picker`) semuanya opsional.

---

## 8. Desain Layar, Navigasi & Visual (Mobile Android)

### Sistem Desain (Adaptasi 3 Mockup)
- **Palet Warna:**
  - Background: `#0D0B14`
  - Surface: `#161322`
  - Elevated Surface: `#1E1A2E`
  - Border / Divider: `#2C2640`
  - Primary Accent (Ungu sinematik): `#6C5CE7`
  - Rating Star (Emas): `#F5C518`
  - Text Primary: `#F4F3F8`
  - Text Secondary: `#9E99B5`
- **Tipografi [Usulan Agen]:** `Plus Jakarta Sans` dibundel lokal di `assets/fonts/` (bukan *runtime download*) agar font tetap konsisten saat aplikasi dibuka 100% offline.
- **Bahasa & Lokalisasi (Keputusan Safin):**
  - Mendukung **2 bahasa (`id` dan `en`)** yang otomatis mengikuti bahasa sistem perangkat (`Locale`), dengan fallback `en` untuk bahasa perangkat lain.
  - Dilengkapi opsi *override* manual di *Settings* (`Ikuti Perangkat` / `Bahasa Indonesia` / `English`) **[Usulan Agen]**.
  - Menggunakan lokalisasi resmi bawaan Flutter (`flutter_localizations` + `l10n.yaml` dengan file `app_id.arb` & `app_en.arb`, ringan tanpa `build_runner`).

### Struktur Layar & Alur

1. **Welcome / Onboarding (hanya tampil pada instalasi baru — terinspirasi Mockup 3):**
   - Latar gelap nuansa proyektor/reel film, ikon clapperboard, judul `SCENEMA.`, subjudul *Your Personal Cinema Journal — Watch. Write. Remember.*
   - Tombol utama: **"Mulai Sekarang (Tanpa Akun)"** → langsung masuk ke tab Home.
   - Tombol sekunder: **"Hubungkan Google Drive"** → sign-in Google, otomatis mengecek apakah `scenema_backup_latest.zip` tersedia di `appDataFolder`, dan jika ada langsung menawarkan **1-tap Restore** (mempercepat pemulihan setelah HP reset).

2. **Main Shell — 3 Tab Bottom Navigation (`Home`, `Stats`, `Settings`):**
   - *Catatan:* Menu `About` dari mockup desktop digabungkan ke dalam `Settings` agar bar navigasi mobile tetap lega.
   - **Tab `Home`:**
     - Search bar (mencari judul & isi teks polos catatan) + tombol `+` untuk menambah tontonan.
     - Baris filter cepat (`Semua` / `Film` / `Series`) + toggle terpisah ikon/chip **Favorit** (agar bisa memfilter *Film Favorit* atau *Series Favorit*), filter Status (`Semua` / `Selesai` / `Lagi Nonton` / `Mau Ditonton`), dan Sort (`Terbaru`, `Rating Tertinggi`, `Judul A–Z`, `Tahun`) **[Usulan Agen]**.
     - Baris horizontal genre/tag *pills* mode **single-select** di v1 (aksen glow ungu saat aktif + tombol `×` untuk reset; dapat dikembangkan ke multi-select di iterasi berikutnya bila dibutuhkan setelah testing) **[Usulan Agen]**.
     - Header nama filter aktif + jumlah item.
     - Grid poster **3 kolom** (`2` kolom otomatis pada layar lebar `< 360dp`), tiap kartu menampilkan poster, judul, tahun, rating pribadi (`★ 8.5`), dan tombol `...` (Edit, Favorit, Hapus), serta 1 kartu akhir `+ Tambah Tontonan` (atau empty state ramah saat koleksi kosong).
   - **Tab `Stats` [Usulan Agen]:**
     - Kartu ringkasan: **Total Ditonton** (khusus `watch_status = 'watched'`, dengan rincian Film vs Series), **Rata-rata Rating Pribadi** (seluruh entri yang memiliki `user_rating`), **Total Favorit** & **Total Entri Bercatatan** (seluruh koleksi).
     - Bar distribusi Status (*Selesai / Lagi Nonton / Mau Ditonton*).
     - Daftar **Top 5 Genre/Tag** favorit (dihitung dari entri `watched`; bila belum ada entri `watched`, otomatis fallback ke seluruh koleksi dengan label jelas).
     - Grafik batang jumlah tontonan **6–12 bulan terakhir** berbasis `watched_date` (khusus `watched`) menggunakan `fl_chart`.
   - **Tab `Settings` (termasuk `About`):**
     - **Google Drive Backup:** status akun, status koneksi/perlu hubungkan ulang, waktu & jumlah item backup terakhir (plus info ketersediaan backup pengaman `prev`), toggle *Auto-Backup*, toggle *Hanya Wi-Fi*, tombol *Backup Sekarang*, *Restore dari Google Drive*, dan *Hubungkan / Putuskan Akun*.
     - **Backup Lokal (Offline):** tombol *Export Backup (`.zip`)* dan *Import Backup (`.zip`)*.
     - **Kelola Tag:** lihat, tambah, ubah nama, dan hapus tag custom.
     - **Bahasa:** `Ikuti Perangkat` / `Bahasa Indonesia` / `English`.
     - **About:** versi aplikasi dan teks atribusi resmi TMDB (*"This product uses the TMDB API but is not endorsed or certified by TMDB."*).

3. **Layar Tambah / Edit Tontonan:**
   - Saat menambah baru & online: langsung fokus pada kolom pencarian TMDB dengan tombol pintas **"Tambah Manual"** yang selalu terlihat.
   - Form lengkap (terisi otomatis dari TMDB atau diisi manual): Poster (preview + pilih/hapus dari galeri), Judul*, Tipe (`Film`/`Series`), Status, Rating Pribadi (`0.5`–`10.0` step `0.5` atau *Belum dirating*), Tanggal Nonton, Tahun Rilis, Durasi (menit), Genre/Tag (multi-select + tambah tag baru *inline*), Sinopsis.

4. **Layar Detail & *My Notes* (adaptasi Mockup 1):**
   - Header backdrop buram + poster tajam, tombol kembali, toggle Favorit (bookmark), dan menu `⋮` (Edit Info, Hapus).
   - Informasi: Judul, `Tahun • Tipe • Durasi`, Rating Pribadi interaktif (`★ 8.5 / 10` — ketuk untuk langsung mengubah), badge kecil rating TMDB jika tersedia, *pill* Status interaktif (`Selesai ▾`), Sinopsis (dapat diperluas jika lebih dari 3 baris), *chip* Genre/Tag.
   - Kartu **My Notes (Keputusan Safin: Opsi 1 — formatting dasar tanpa sisip gambar):**
     - Header label `My Notes`, info `Last edited: ...`, dan indikator status simpan.
     - Toolbar 1 baris: `Bold`, `Italic`, `Underline`, `Bullet List`, `Numbered List` (menggunakan `flutter_quill`).
     - Area penulisan lega dengan *auto-save* **debounce 2 detik** + tombol eksplisit **Simpan Catatan** agar pengguna merasa tenang catatan sudah tersimpan.

---

## 9. Diserahkan ke Tahap Perencanaan (`PLAN.md`) & Builder

Hal-hal implementasi berikut sengaja diserahkan ke tahap `/plan`:
- Struktur direktori dan pemisahan modul Dart (`lib/core`, `lib/data`, `lib/features/...`).
- Pemilihan versi paket di `pubspec.yaml` yang kompatibel dengan Flutter SDK terbaru saat instalasi.
- Detail animasi transisi antarlayar, helper format tanggal/durasi, dan widget reusable.
- Strategi dan cakupan pengujian (unit test SQLite, pipeline `.zip` + rollback restore, parser TMDB, dan widget test alur utama).
