# AturAja

AturAja membantu mahasiswa mengelola tugas kuliah dan keuangan pribadi dalam satu aplikasi. Dari **Beranda**, pengguna dapat melihat tenggat tugas dan ringkasan keuangan, memindai struk belanja, atau mengubah catatan bebas menjadi tugas dan transaksi. Pengguna dapat meninjau dan mengoreksi hasil pembacaan sebelum menyimpannya.

**Kelompok PMO (Positive Mindset Only)** · Proyek Pemrograman Mobile

| Anggota | NIM |
| --- | --- |
| Christein Akadojuanrich Habayaki Purba | 241401012 |
| Cristoval Pratama Siahaan | 241401057 |
| M. Zidan Ruriano AG | 241401063 |

**Isi dokumentasi** · [Cara menggunakan aplikasi](#cara-menggunakan-aplikasi) · [Setup Android](#setup-android) · [Penyimpanan data](#penyimpanan-data) · [Struktur proyek](#struktur-proyek) · [Pengujian dan rilis](#pengujian-dan-rilis) · [Pemecahan masalah](#pemecahan-masalah)

## Cara menggunakan aplikasi

Jika AturAja sudah terpasang di ponsel, buka aplikasi dan masuk menggunakan Google atau email dan kata sandi. Untuk akun email baru, pilih pendaftaran, isi formulir, lalu buka tautan verifikasi di email. Kembali ke AturAja dan tekan **Saya sudah verifikasi** untuk melanjutkan ke Beranda.

| Tab | Kegunaan |
| --- | --- |
| **Beranda** | Melihat ringkasan tugas dan keuangan serta membuka aksi cepat seperti **Tambah Tugas**, **Scan Struk**, dan **Brain Dump**. |
| **Keuangan** | Mencatat pemasukan atau pengeluaran, melihat rincian transaksi, dan memeriksa pengeluaran per kategori. |
| **Tugas** | Membuat tugas, mencari atau memfilter daftar berdasarkan kategori dan status, serta menandai pekerjaan selesai. |
| **Profil** | Mengedit profil, mengatur anggaran dan notifikasi, mengelola cadangan, serta membuka pengaturan privasi. |

### Mencatat tugas dan tenggat

1. Dari **Beranda**, pilih **Tambah Tugas**. Misalnya, masukkan judul *Kumpulkan laporan praktikum*.
2. Pilih kategori, isi deskripsi bila diperlukan, lalu tentukan tanggal dan jam tenggat. Simpan tugas.
3. Buka tab **Tugas** untuk memeriksa tenggat. Gunakan pencarian atau filter untuk menemukan tugas, lalu edit jika jadwal berubah atau tandai selesai setelah dikumpulkan.
4. Untuk menerima pengingat, aktifkan notifikasi tenggat melalui **Profil** dan izinkan notifikasi AturAja di pengaturan ponsel.

### Mencatat uang masuk, uang keluar, dan anggaran

1. Buka **Keuangan** dan pilih **Tambah pemasukan** atau **Tambah pengeluaran**. Misalnya, untuk makan siang seharga Rp15.000, pilih pengeluaran.
2. Masukkan nominal, keterangan, dan kategori yang sesuai, lalu simpan. Buka transaksi dari daftar untuk melihat detail, mengedit, atau menghapus catatan yang keliru.
3. Buka **Profil → Limit Anggaran** untuk menetapkan batas pengeluaran bulanan. Aktifkan peringatan anggaran jika ingin menerima pemberitahuan ketika pengeluaran mencapai 80% dan 100% dari batas.

### Memasukkan data lewat Scan Struk dan Brain Dump

| Fitur | Langkah penggunaan |
| --- | --- |
| **Scan Struk** | Buka pemindai dari Beranda atau Keuangan. Izinkan akses kamera untuk memotret struk, atau pilih gambar dari galeri. Tunggu pembacaan selesai, cocokkan nominal dan keterangan dengan struk asli, lalu konfirmasi untuk mencatat transaksi. |
| **Brain Dump** | Buka **Brain Dump** dari Beranda. Tulis, misalnya, *Tadi beli makan Rp15.000. Besok jam 10 pagi kumpulkan laporan praktikum.* Jalankan pemrosesan, periksa bagian keuangan dan tugas, koreksi nominal atau tenggat, lalu simpan item yang diinginkan. Jadwal masuk ke daftar tugas. |

Pemindai memakai ML Kit untuk membaca teks pada perangkat. Firebase AI Logic dengan Gemini membantu menyusun hasil struk dan memilah isi Brain Dump. Kedua fitur memiliki parser lokal sebagai cadangan saat permintaan AI gagal. Selalu cocokkan hasil dengan input, terutama total belanja dan tanggal relatif seperti *besok*.

### Mengelola akun, cadangan, dan ekspor

- **Profil → Cadangan Cloud** menampilkan status sinkronisasi. Aktifkan pencadangan otomatis atau jalankan sinkronisasi manual setelah masuk ke akun.
- **Profil → Privasi & Keamanan** menyediakan kunci aplikasi dengan PIN atau biometrik pada perangkat yang mendukungnya. Di sini pengguna juga dapat mengekspor data atau menghapus akun.
- Untuk membuka transaksi di spreadsheet, pilih ekspor CSV. Gunakan JSON untuk data terstruktur atau ZIP untuk memperoleh kumpulan file sekaligus. Lanjutkan dengan pilihan simpan atau bagikan yang ditampilkan perangkat.
- Pengaturan notifikasi mencakup pengingat tenggat, anggaran, dan pesan **Roasting**. **Simulasi NLP** di Profil menyediakan layar terpisah untuk mencoba klasifikasi teks berdasarkan kata kunci.

## Setup Android

Panduan ini menggunakan Android Studio dan contoh perintah PowerShell. Repositori juga memuat host iOS. Langkah konfigurasi Firebase dan penandatanganan di bawah ditujukan untuk Android.

### 1. Siapkan lingkungan pengembangan

| Kebutuhan | Konfigurasi proyek |
| --- | --- |
| Flutter dan Dart | Dependensi terkunci membutuhkan Flutter **3.47.0 atau lebih baru** dengan Dart **3.13.2 hingga sebelum 4.0.0**. Periksa keduanya lewat `flutter --version`. |
| Android Studio | Pasang plugin Flutter dan Dart. Di SDK Manager, pasang **Android SDK Platform 37**, Platform-Tools, dan Command-line Tools. Proyek menggunakan target kompilasi Java/Kotlin 17. |
| Perangkat | Buat emulator melalui **Device Manager** atau hubungkan ponsel dengan **USB debugging** aktif. Gunakan perangkat dengan layanan Google untuk mencoba Google Sign-In. |
| Firebase | Untuk memakai backend tim, minta akses atau konfigurasi aplikasi Android dari pengelola proyek **aturaja-ai**. Untuk backend sendiri, ikuti langkah konfigurasi di bawah pada proyek Firebase milikmu. |

### 2. Ambil kode dan pasang dependensi

Untuk salinan baru, jalankan perintah berikut. Jika proyek sudah ada di komputer, langsung buka folder yang berisi `pubspec.yaml` dan jalankan dua perintah Flutter.

```powershell
git clone https://github.com/LAVOTSIRC/AturAja.git
cd AturAja
flutter doctor -v
flutter pub get
```

Selesaikan masalah pada bagian **Android toolchain** yang dilaporkan Flutter. Jika lisensi Android belum diterima, jalankan `flutter doctor --android-licenses`. Di Android Studio, gunakan **File → Open** dan pilih folder utama proyek agar konfigurasi Flutter terbaca.

### 3. Hubungkan aplikasi ke Firebase

1. Buka **Firebase Console → Project settings → Your apps**. Pilih aplikasi Android dengan package **com.aturaja.app**, atau daftarkan package tersebut jika menggunakan proyek sendiri.
2. Unduh **google-services.json** untuk aplikasi itu dan simpan sebagai **android/app/google-services.json**. File ini disediakan per lingkungan dan diabaikan Git. Aplikasi Android menginisialisasi Firebase melalui konfigurasi native saat startup.
3. Pada proyek Firebase baru, aktifkan **Authentication → Sign-in method → Email/Password** dan **Google**, buat database **Cloud Firestore**, lalu siapkan **Firebase AI Logic** dengan penyedia **Gemini Developer API** untuk fitur AI. Jika memakai backend tim, gunakan layanan yang sudah dikonfigurasi pengelola.
4. Untuk Google Sign-In, daftarkan fingerprint **SHA-1** sertifikat debug pada aplikasi Android yang sama. Setelah Gradle tersinkron dan wrapper tersedia, jalankan perintah berikut dari folder utama. Ambil nilai **SHA1** pada **Variant: debug**, tambahkan di **Project settings → Your apps**, lalu unduh ulang dan ganti `android/app/google-services.json`.

   ```powershell
   Push-Location android
   .\gradlew.bat signingReport
   Pop-Location
   ```

Untuk proyek Firebase baru, pengelola perlu menerapkan aturan dan indeks dari repositori. Dengan Firebase CLI terpasang, jalankan dari folder utama dan ganti `ID_PROYEK_FIREBASE` dengan ID tujuan. Opsi `--project` menentukan backend yang akan diperbarui. Pengguna backend tim yang sudah dikonfigurasi dapat langsung menjalankan aplikasi.

```powershell
firebase login
firebase deploy --only "firestore:rules,firestore:indexes" --project ID_PROYEK_FIREBASE
```

### 4. Jalankan aplikasi dan daftarkan App Check debug

1. Nyalakan emulator atau hubungkan ponsel. Di Android Studio, pilih perangkat di toolbar, buka **lib/main.dart**, lalu klik **Run ▶**. Untuk menjalankannya lewat terminal, gunakan perintah berikut.

   ```powershell
   flutter devices
   flutter run
   ```

2. Jika beberapa perangkat terdeteksi, pakai `flutter run -d ID_PERANGKAT` dengan ID dari `flutter devices`.
3. Pada instalasi debug baru, buka **Logcat** dan cari **DebugAppCheckProvider**. Daftarkan token instalasi tersebut di **Firebase Console → App Check → Apps → aplikasi Android → Manage debug tokens**. Buka ulang aplikasi setelah menyimpan token. Simpan token secara privat. Lihat [panduan App Check](docs/firebase-app-check.md).
4. Untuk memeriksa hasil setup, masuk ke aplikasi, buat satu tugas, lalu buka kembali tab Tugas. Uji **Cadangan Cloud** untuk memeriksa akses Firestore dan coba **Scan Struk** pada perangkat untuk memeriksa kamera serta OCR. Periksa Logcat jika ingin memastikan permintaan AI berhasil karena hasil juga bisa berasal dari parser lokal.

## Penyimpanan data

| Data | Perilaku |
| --- | --- |
| Tugas, transaksi, dan profil | Aplikasi menyimpan snapshot lokal per UID Firebase melalui SharedPreferences dan menyinkronkan data ke Cloud Firestore. Sinkronisasi manual mengunggah data lokal serta mempertahankan dokumen cloud dengan ID lain. |
| Pengaturan dan tema | Preferensi tersimpan pada perangkat. |
| Foto struk | File gambar tersimpan di direktori dokumen aplikasi. Transaksi menyimpan path gambar sehingga foto pada perangkat asal tidak otomatis tersedia di perangkat kedua. |

Data cloud berada di bawah `users/{uid}` dengan dokumen profil di `profile/main`, tugas di `tasks/{taskId}`, transaksi di `transactions/{transactionId}`, dan metadata di `meta/state`. Akses per pengguna diatur dalam [firestore.rules](firestore.rules).

## Struktur proyek

| Lokasi | Tanggung jawab |
| --- | --- |
| [lib/main.dart](lib/main.dart) dan [lib/config/](lib/config/) | Inisialisasi aplikasi dan Firebase, penyedia state, navigasi GoRouter, dan pengalihan berdasarkan sesi. |
| [lib/screens/](lib/screens/) dan [lib/widgets/](lib/widgets/) | Halaman, formulir, modal, navigasi utama, dan komponen antarmuka. |
| [lib/providers/](lib/providers/) dan [lib/data/](lib/data/) | State dengan Provider, model data, penyimpanan lokal, dan repository Firestore. |
| [lib/services/](lib/services/) | Autentikasi, OCR, AI, kamera, notifikasi, kunci aplikasi, dan ekspor. |
| [lib/theme/](lib/theme/), [lib/utils/](lib/utils/), dan [assets/](assets/) | Tema Material, tipografi, format, validasi, font, dan gambar aplikasi. |
| [android/](android/) dan [ios/](ios/) | Proyek native, konfigurasi platform, dan proses build. |
| [test/](test/) dan [tool/](tool/) | Tes aplikasi, tes aturan Firestore, dan alat pembuat aset splash. |

## Pengujian dan rilis

Jalankan analisis dan tes dari folder utama sebelum membuat artefak distribusi.

```powershell
flutter analyze
flutter test
```

Tes aturan Firestore memakai emulator lokal pada port 8080. Dengan Node.js, npm, Firebase CLI, dan Java yang kompatibel dengan emulator terpasang, jalankan perintah berikut dari folder utama. Suite menggunakan ID proyek uji `demo-aturaja`.

```powershell
npm --prefix test/rules ci
firebase emulators:exec --only firestore --project demo-aturaja "npm --prefix test/rules test"
```

Untuk rilis Android, perbarui nomor versi dan build di [pubspec.yaml](pubspec.yaml). Konfigurasikan keystore melalui file lokal `android/key.properties` dengan properti `storeFile`, `storePassword`, `keyAlias`, dan `keyPassword`. Gradle memakai **debug key** jika file tersebut belum tersedia. Untuk distribusi Google Play, siapkan upload key, daftarkan fingerprint sertifikat yang menandatangani aplikasi terpasang, dan konfigurasikan [App Check dengan Play Integrity](docs/firebase-app-check.md).

| Tujuan | Perintah dari folder utama | Hasil |
| --- | --- | --- |
| APK untuk pemasangan langsung | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| Android App Bundle untuk Google Play | `flutter build appbundle --release` | `build/app/outputs/bundle/release/app-release.aab` |

## Pemecahan masalah

| Gejala | Yang perlu diperiksa |
| --- | --- |
| `flutter pub get` menolak versi SDK | Jalankan `flutter --version`. Cocokkan versi Flutter dan Dart dengan persyaratan pada langkah 1. |
| Perangkat belum muncul | Jalankan `flutter devices`. Pastikan emulator sudah menyala atau ponsel telah menyetujui izin USB debugging. |
| Build melaporkan `google-services.json` hilang | Periksa lokasi dan ejaan `android/app/google-services.json`, termasuk kemungkinan akhiran unduhan seperti `(1)`. |
| Google Sign-In gagal tetapi login email berhasil | Periksa provider Google, package aplikasi, dan SHA-1 sertifikat yang digunakan. Ambil ulang konfigurasi Firebase setelah pengaturan diperbarui. |
| Layar verifikasi tetap terbuka | Periksa inbox atau spam, buka tautan terbaru, lalu kembali ke aplikasi dan tekan **Saya sudah verifikasi**. Gunakan kirim ulang jika diperlukan. |
| Firestore menampilkan `PERMISSION_DENIED` | Periksa sesi pengguna, proyek Firebase tujuan, aturan yang terpasang, serta status App Check jika enforcement aktif. |
| AI melaporkan `App attestation failed` | Untuk debug, cocokkan token instalasi di Logcat dengan daftar App Check. Untuk rilis, periksa konfigurasi Play Integrity dan sertifikat distribusi. |
| Pengingat belum muncul | Periksa waktu tenggat, pengaturan notifikasi aplikasi, serta izin notifikasi AturAja pada perangkat. |
