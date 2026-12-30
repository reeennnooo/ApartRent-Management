# ApartRent Management

Aplikasi Android manajemen sewa apartemen bulanan (skala **100–300 unit**) yang dibangun menggunakan **Flutter (Dart, Material 3)** dengan tema korporat **Biru Navy & Putih** (`Inter`), kontrol akses berbasis peran (**RBAC**), pembayaran **Midtrans (QRIS Dinamis 15 menit & Virtual Account BCA/Mandiri/BNI/BRI)**, pengiriman tagihan via **WhatsApp & Email**, pencetakan **Kuitansi PDF**, ekspor **CSV**, serta penyimpanan lokal **SQLite** yang siap disambungkan ke backend **REST API + PostgreSQL**.

> **Kondisi Awal Kosong Bersih**: Saat pertama kali dijalankan, aplikasi dimulai dengan **0 unit, 0 tagihan, 0 transaksi riwayat, dan 0 audit log** agar langsung siap digunakan untuk operasional pribadi. Hanya **1 akun Admin** bawaan dan konfigurasi default yang tersedia.

---

## Fitur Utama

1. **Identitas Visual & Material 3**
   - Header / AppBar Navy `#0B1B32`, aksen & tombol utama `#142F55`, latar lembut `#F0F4F9`, kartu putih `#FFFFFF`.
   - Indikator status warna: **Lunas** (`#10B981`), **Menunggu** (`#F59E0B`), **Terlambat** (`#F43F5E`).
   - Tipografi `Inter` via `google_fonts` (terbundel lokal untuk dukungan offline penuh).

2. **Akses Tunggal 1 Admin**
   - **1 Akun Admin** (`admin@apartrent.id`, PIN bawaan: `123456`) dengan akses penuh ke seluruh fitur.
   - Nama, email login, dan PIN akun Admin dapat diedit langsung melalui tab **Pengaturan**.

3. **5 Tab Navigasi Utama**
   - **Dasbor**: 4 kartu KPI (Okupansi Unit, Total Tagihan Bulan Ini, Total Lunas & % koleksi, Belum Terbayar), grafik batang pemasukan 6 bulan terakhir, diagram proporsi kanal QRIS vs VA, dan daftar tagihan jatuh tempo terdekat.
   - **Tagihan**: Sewa bulanan saja (**Sewa Pokok + Denda Keterlambatan opsional**, tanpa IPL/utilitas), filter Periode (`YYYY-MM`), Tower, Status, pencarian teks, **paginasi 25 baris/halaman**, tombol **Generate Massal**, **WA H-2**, **Kirim (WA/Email)**, dan **QRIS / VA**.
   - **Riwayat & Rekonsiliasi**: Daftar transaksi lunas lengkap dengan No. Kuitansi, ID Transaksi Midtrans, waktu lunas, kanal bayar, cetak/simpan **Kuitansi PDF**, serta **Ekspor CSV**.
   - **Master Unit & Kontrak**: Daftar unit per tower/lantai dengan field lengkap (`Nomor Unit`, `Tower`, `Lantai`, `Tipe Studio/1BR/2BR`, `Nama Penyewa`, `No. HP/WA`, `Email`, `Tarif Sewa Bulanan`, `Status Terisi/Kosong`) serta petunjuk **Tanggal, Bulan, dan Tahun batas pembayaran bulanan** dan **Tanggal, Bulan, dan Tahun saat pembayaran dilakukan penyewa** (sinkron otomatis saat tagihan lunas + tombol cepat *Catat Tgl Bayar*).
   - **Pengaturan & Audit Log**: Konfigurasi **Tagih Otomatis WhatsApp H-2**, Midtrans (`Server Key`, `Client Key`, `Webhook URL`, Mode Sandbox/Produksi), nominal denda & tanggal jatuh tempo default, Manajemen Akun Admin, cek pembaruan aplikasi, tombol **Kosongkan Data Operasional**, dan tabel **Audit Log Aktivitas**.

4. **Tagih Otomatis WhatsApp H-2 Jatuh Tempo (`PT Sahabat Sakinah Amanah`)**
   - Sistem penjadwalan latar belakang Android (`WaReminderJobService` berbasis `JobScheduler`) memeriksa secara berkala tagihan yang belum lunas maupun unit terisi yang jatuh tempo tepat **2 hari lagi (H-2)**.
   - Pesan otomatis tersusun rapi & sopan: diawali salam dari **PT Sahabat Sakinah Amanah**, menjelaskan seluruh rincian data sewa/unit (No. Tagihan, Unit/Tower/Lantai, Nama Penyewa, Periode, Sewa Pokok, Denda, Total, Batas Bayar lengkap, serta No. VA bila tersedia), dan diakhiri ucapan terima kasih.
   - Mendukung 2 mode di tab **Pengaturan**:
     - **WhatsApp HP (Otomatis Antrean + Notifikasi)**: menampilkan notifikasi Android & banner di aplikasi sehingga Admin dapat mengirim seluruh antrean H-2 dalam 1 ketuk langsung ke aplikasi WhatsApp tanpa biaya gateway.
     - **Fonnte API / Custom WA Business REST API**: mengirim pesan WhatsApp ke nomor penyewa secara **otomatis penuh di latar belakang** tanpa perlu membuka aplikasi, lengkap dengan pencegahan duplikat dan catatan Audit Log.

---

## Arsitektur Teknis

Proyek menggunakan struktur *feature-first Clean Architecture* dengan **Riverpod** dan pemisahan lapisan repositori/layanan:

```text
lib/
├── core/
│   ├── constants/        # Palet warna & konstanta bisnis
│   ├── database/         # SQLite (sqflite) schema & index untuk 100–300+ unit
│   ├── network/          # ApiClient (Dio) siap integrasi REST API + PostgreSQL
│   ├── providers/        # Riverpod DI providers
│   ├── security/         # RbacGuard (matriks izin Admin vs Staf Keuangan)
│   ├── services/         # MidtransService, MidtransWebhookHandler, NotificationService,
│   │                     # PdfReceiptService, CsvExportService
│   ├── theme/            # Material 3 ThemeData (Navy/White + Inter)
│   └── utils/            # Format Rupiah, tanggal ID, periode YYYY-MM, normalisasi WA
└── features/
    ├── auth/             # Login, Role Switcher, UserRepository
    ├── shell/            # Bottom Navigation 5 Tab (RBAC-aware)
    ├── dashboard/        # KPI, Bar Chart, Pie Chart, Jatuh Tempo Terdekat
    ├── invoices/         # Paginasi 25/hal, Generate Massal, QRIS/VA, WA/Email
    ├── history/          # Rekonsiliasi Lunas, PDF Receipt, CSV Export
    ├── units/            # Master Unit & Kontrak (CRUD Admin / Read-Only Staf)
    └── settings/         # Midtrans Config, Akun, Reset Data, Audit Log
```

### Menyambungkan ke Backend REST API + PostgreSQL
Seluruh fitur mengakses data melalui kontrak abstrak (`UnitRepository`, `InvoiceRepository`, `UserRepository`, `SettingsRepository`, `AuditLogRepository`) di `lib/core/providers/core_providers.dart`. Untuk bermigrasi dari SQLite lokal ke backend REST API + PostgreSQL:
1. Isi **REST API Base URL** pada menu *Pengaturan* (atau lewat konfigurasi environment).
2. Buat implementasi `Remote*Repository` yang memanggil endpoint backend menggunakan `ApiClient`.
3. Ganti provider repositori di `lib/core/providers/core_providers.dart` dari `Sqlite*Repository` ke `Remote*Repository` tanpa mengubah kode UI.

---

## 1. Cara Menjalankan di Emulator atau HP Android

### Prasyarat
- **Flutter SDK** >= 3.24 (diuji pada Flutter 3.50 / Dart 3.14)
- **Android SDK Platform 36** (Target Android API 36, minSdk 24)
- **JDK 17** atau lebih baru
- Emulator Android (Android Studio AVD) atau HP Android dengan *USB Debugging* aktif

### Langkah Menjalankan
```bash
# 1. Masuk ke direktori proyek
cd apartrent_management

# 2. Unduh seluruh dependensi Dart & Flutter
flutter pub get

# 3. Verifikasi tidak ada error statis
flutter analyze

# 4. Jalankan unit & widget test
flutter test

# 5. Cek perangkat / emulator yang terhubung
flutter devices

# 6. Jalankan aplikasi di emulator atau HP Android
flutter run
```

---

## 2. Cara Mengisi Kredensial Midtrans Sandbox & Pengujian

1. Daftar / masuk ke [Midtrans Dashboard Sandbox](https://dashboard.sandbox.midtrans.com/).
2. Buka menu **Settings → Access Keys**, lalu salin:
   - **Server Key** (diawali `SB-Mid-server-...`)
   - **Client Key** (diawali `SB-Mid-client-...`)
3. Pada aplikasi **ApartRent Management**, masuk sebagai **Admin** (`admin@apartrent.id`, PIN `123456`).
4. Buka tab **Pengaturan** (tab ke-5):
   - Pastikan toggle berada di **Mode Sandbox**.
   - Tempelkan **Midtrans Server Key** dan **Midtrans Client Key**.
   - Atur **Webhook Notification URL** (mis. URL backend Anda `https://api.domainanda.com/webhooks/midtrans` yang juga didaftarkan pada Midtrans Dashboard → *Settings → Configuration → Payment Notification URL*).
   - Klik **Simpan Konfigurasi**.
5. **Pengujian QRIS / Virtual Account & Webhook**:
   - Tambahkan minimal 1 unit berstatus **Terisi** di tab **Unit**.
   - Buka tab **Tagihan** → klik **Generate Massal**.
   - Ketuk tombol **QRIS / VA** pada tagihan:
     - **QRIS Dinamis**: menampilkan kode QR beserta **hitung mundur 15 menit**.
     - **Virtual Account**: pilih **BCA**, **Mandiri**, **BNI**, atau **BRI**, lalu tekan **Salin VA**.
     - **Simulasi Lunas**: tekan tombol **Simulasi Lunas** untuk memproses payload webhook Midtrans melalui verifikasi `SHA-512 signature_key`, melunasi tagihan secara otomatis, menerbitkan No. Kuitansi (`KWT/YYYYMM/XXXX`), dan mencatatnya ke **Riwayat** serta **Audit Log**.
     - Jika Server Key belum diisi, aplikasi otomatis berjalan pada **Mode Simulasi Lokal** sehingga seluruh alur tetap dapat diuji secara offline.

---

## 3. Langkah Build APK & Android App Bundle (`.aab`) untuk Google Play Store

Aplikasi telah dikonfigurasi untuk **Android API 36** (`compileSdk = 36`, `targetSdk = 36`, `minSdk = 24`) dengan `applicationId = "com.apartrent.management"`.

### A. Build APK untuk Pengujian / Distribusi Internal
```bash
flutter build apk --release
```
Hasil APK berada di: `build/app/outputs/flutter-apk/app-release.apk`.

### B. Persiapan Upload Keystore (Khusus Rilis Google Play Store)
1. Buat file keystore upload (simpan di luar repositori atau di folder yang diabaikan Git):
   ```bash
   mkdir -p keystore
   keytool -genkey -v \
     -keystore keystore/apartrent-upload-keystore.jks \
     -keyalg RSA -keysize 2048 -validity 10000 \
     -alias apartrent_upload
   ```
2. Salin `android/key.properties.example` menjadi `android/key.properties`:
   ```bash
   cp android/key.properties.example android/key.properties
   ```
3. Isi kredensial keystore Anda pada `android/key.properties`:
   ```properties
   storePassword=PASSWORD_KEYSTORE_ANDA
   keyPassword=PASSWORD_KEY_ANDA
   keyAlias=apartrent_upload
   storeFile=../keystore/apartrent-upload-keystore.jks
   ```
   > **Keamanan**: File `android/key.properties` dan `*.jks` sudah dimasukkan ke `.gitignore` agar tidak pernah ter-commit ke Git.

### C. Build `.aab` (Android App Bundle)
1. Perbarui versi pada `pubspec.yaml` bila merilis pembaruan (`version: 1.0.0+1` → `1.0.1+2`).
2. Jalankan perintah build AAB:
   ```bash
   flutter build appbundle --release
   ```
3. Berkas siap unggah ke **Google Play Console** berada di:
   ```text
   build/app/outputs/bundle/release/app-release.aab
   ```
4. Unggah `app-release.aab` ke *Google Play Console → Testing / Production → Create new release*, lengkapi deskripsi aplikasi, kebijakan privasi, dan kirim untuk ditinjau.

---

## 4. Update Langsung Tanpa Uninstall & Notifikasi Update di Aplikasi

Aplikasi dilengkapi sistem **In-App Update** berbasis **GitHub Releases** serta penandatanganan rilis permanen melalui **GitHub Actions Secrets** (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`):

- **Otomatis Mendeteksi Rilis Baru**: Saat aplikasi dibuka, `AppUpdateService` mengecek rilis terbaru di `reeennnooo/ApartRent-Management` secara senyap. Jika ditemukan versi lebih tinggi, muncul **Dialog Notifikasi Update**, **Banner Update** di atas layar, serta indikator titik pada ikon update di AppBar.
- **Unduh & Pasang Langsung di HP**: Ketuk **Unduh & Pasang** untuk mengunduh berkas `.apk` dengan progres real-time dan langsung membuka installer Android melalui `AppUpdateFileProvider` (tanpa uninstall, seluruh data SQLite tetap aman).
- **Cara Merilis Versi Baru di Masa Depan**:
  1. Naikkan versi pada `pubspec.yaml` (mis. `version: 1.1.0+2` → `version: 1.2.0+3`).
  2. `git commit` dan `git push origin main`.
  3. GitHub Actions otomatis mengompilasi APK/AAB dengan Release Keystore yang sama dan memublikasikan rilis baru; seluruh perangkat terpasang otomatis menerima notifikasi update!

