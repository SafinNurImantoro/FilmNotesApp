# Panduan Setup TMDB API Key & Google Drive OAuth (Scenema)

Panduan singkat ini berisi seluruh langkah yang perlu dilakukan di akun pribadi untuk mengaktifkan pencarian **TMDB** dan backup otomatis **Google Drive** pada aplikasi Android **Scenema** (`com.safin.scenema`).

> **Catatan keamanan:** Dokumen ini sengaja tidak menyimpan password keystore maupun API key. Jangan pernah meng-commit `secrets.json`, `android/key.properties`, atau file `*.jks` / `*.keystore` ke repository Git.

---

## 1. Identitas & Sidik Jari SHA-1 Aplikasi

| Item | Nilai |
| :--- | :--- |
| **Package Name / `applicationId`** | `com.safin.scenema` |
| **Debug SHA-1** | `CF:BA:1C:1E:22:33:58:5D:67:CA:1E:D8:3A:BA:F4:E0:71:47:CA:DE` |
| **Release SHA-1** | `27:A7:8B:25:BB:84:3D:C7:11:D6:B0:E3:FC:DB:E5:17:23:B4:7C:5A` |
| **Lokasi Release Keystore** | `android/app/upload-keystore.jks` *(lokal, gitignored)* |
| **Lokasi Signing Config** | `android/key.properties` *(lokal, gitignored)* |

### Peringatan Backup Keystore
**Wajib backup** dua file berikut ke tempat pribadi yang aman (misalnya password manager atau cloud drive pribadi terenkripsi):
1. `android/app/upload-keystore.jks`
2. `android/key.properties` (berisi password keystore & alias `upload`)

Jika keystore ini hilang atau diganti pada build APK berikutnya:
- Android menolak update in-place sehingga pengguna harus *uninstall* APK lama (menghapus database lokal).
- Google OAuth untuk build release akan berhenti bekerja sampai SHA-1 baru didaftarkan ulang di Google Cloud Console.

---

## 2. Mendapatkan TMDB API Key (Gratis)

1. Daftar atau masuk di [themoviedb.org](https://www.themoviedb.org/).
2. Buka **Settings → API** lalu ajukan permintaan API Key kategori **Developer** (gratis untuk proyek pribadi/non-komersial).
3. Salin **API Key (v3 auth)**.
4. Buka file lokal `secrets.json` di root project (sudah masuk `.gitignore`; template tersedia di `secrets.example.json`):
   ```json
   {
     "TMDB_API_KEY": "ISI_API_KEY_TMDB_V3_DI_SINI",
     "GOOGLE_WEB_CLIENT_ID": "ISI_WEB_OAUTH_CLIENT_ID_DI_SINI"
   }
   ```

---

## 3. Setup Google Cloud Console (Google Drive Backup `appDataFolder`)

Aplikasi ini menggunakan scope `https://www.googleapis.com/auth/drive.appdata` sehingga file backup hanya tersimpan di ruang tersembunyi khusus aplikasi pada Google Drive masing-masing pengguna.

### 3.1 Buat Project & Aktifkan Google Drive API
1. Buka [Google Cloud Console](https://console.cloud.google.com/).
2. Buat project baru (contoh: `Scenema Personal`).
3. Masuk ke **APIs & Services → Library**.
4. Cari **Google Drive API**, lalu klik **Enable**.

### 3.2 Konfigurasi OAuth Consent Screen (*Testing* + *Test Users*)
1. Masuk ke **APIs & Services → OAuth consent screen** (atau **Google Auth Platform → Branding / Audience** pada UI baru).
2. Pilih tipe pengguna **External**.
3. Isi nama aplikasi (`Scenema`), email dukungan, dan email developer.
4. Pada bagian **Data Access / Scopes**, tambahkan scope:
   - `https://www.googleapis.com/auth/drive.appdata`
5. Biarkan status publikasi tetap **Testing** (gratis, tanpa proses verifikasi Play Store).
6. Pada bagian **Test users**, tambahkan seluruh alamat Gmail yang akan memakai aplikasi (email Safin dan email teman).

> **Catatan mode *Testing*:** Refresh token Google OAuth pada mode *Testing* dapat kedaluwarsa setelah sekitar 7 hari. Jika *silent sign-in* gagal, Scenema tetap berjalan normal secara offline dan menampilkan tombol untuk menghubungkan ulang akun di tab **Settings**.

### 3.3 Buat OAuth Client ID (Android Debug, Android Release & Web Application)
1. Masuk ke **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Buat **2 client ID tipe Android** dengan **Package name** yang sama (`com.safin.scenema`):
   - **Scenema Debug:** masukkan **Debug SHA-1**  
     `CF:BA:1C:1E:22:33:58:5D:67:CA:1E:D8:3A:BA:F4:E0:71:47:CA:DE`
   - **Scenema Release:** masukkan **Release SHA-1**  
     `27:A7:8B:25:BB:84:3D:C7:11:D6:B0:E3:FC:DB:E5:17:23:B4:7C:5A`
3. Buat **1 client ID tipe Web application** (biarkan *Authorized redirect URIs* kosong).
   - Salin Client ID-nya (`...apps.googleusercontent.com`) ke field `GOOGLE_WEB_CLIENT_ID` di file lokal `secrets.json`.
   - Karena `google_sign_in` v7 di Android menggunakan **Credential Manager**, tanpa `google-services.json` nilai *Web Client ID* ini **wajib** diteruskan sebagai `serverClientId` (sudah di-wire otomatis oleh aplikasi dari `secrets.json`).
4. Simpan. Tidak perlu menaruh file `google-services.json` selama `GOOGLE_WEB_CLIENT_ID` terisi di `secrets.json`.

---

## 4. Menjalankan & Mem-build APK dengan `secrets.json`

### Mode Debug
```powershell
flutter run --dart-define-from-file=secrets.json
```

### Build APK Release (ditandatangani dengan `upload-keystore.jks`)
```powershell
flutter build apk --release --dart-define-from-file=secrets.json
```

Output APK berada di:
```text
build/app/outputs/flutter-apk/app-release.apk
```

> **Tip Windows (lintas drive `C:` ↔ `E:`):** Jika `flutter build apk` gagal karena error Kotlin incremental cache (`Could not close incremental caches`), jalankan Gradle langsung dengan `-Pkotlin.incremental=false` (contoh untuk release):
> ```powershell
> .\android\gradlew.bat -p android assembleRelease "-Pkotlin.incremental=false" "-Pdart-defines=$([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('TMDB_API_KEY=ISI_KEY'))),$([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('GOOGLE_WEB_CLIENT_ID=ISI_CLIENT_ID')))"
> ```

### Cek Ulang Sidik Jari SHA-1 (Jika Dibutuhkan)
```powershell
# Debug SHA-1
& "$env:JAVA_HOME\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -alias androiddebugkey

# Release SHA-1 (masukkan password saat diminta)
& "$env:JAVA_HOME\bin\keytool.exe" -list -v -keystore "android\app\upload-keystore.jks" -alias upload
```
