# Aktifitasku
## Pencatat aktifitas untuk data pengisian timesheet

**Aktifitasku v2.1** adalah aplikasi ringan berbasis PowerShell + Windows Forms yang berjalan di System Tray Windows untuk mengingatkan dan mencatat aktifitas harian Anda secara berkala, lengkap dengan pengaturan interval dinamis dan fitur rekap timesheet bawaan.

---

### Persyaratan

- Windows dengan **Windows PowerShell** (sudah tersedia bawaan di Windows).

---

### Cara Menjalankan (Direkomendasikan)

1. Unduh rilis terbaru (`v2.1.261231`) dari halaman [Releases](https://github.com/buayaonline/Aktifitasku/releases/latest) dan ekstrak ke folder pilihan Anda (misalnya `C:\aktifitasku` atau `D:\Tools\aktifitasku`).
2. Pastikan file `aktifitasku-v2.1.261231.ps1` (versi terbaru) dan `aktifitasku.bat` berada dalam folder yang sama.
3. Klik ganda **`aktifitasku.bat`** (atau jalankan dari Command Prompt / PowerShell).
   - Launcher otomatis mendeteksi skrip `aktifitasku-*.ps1` terbaru dan menjalankannya dengan `-NoProfile -ExecutionPolicy Bypass` tanpa perlu menjalankan `Unblock-File` atau mengubah `ExecutionPolicy`.

### Cara Manual via PowerShell

Jika ingin menjalankan file `.ps1` secara langsung tanpa `aktifitasku.bat`:

1. Buka PowerShell di folder tempat skrip disimpan.
2. Buka blokir file (cukup sekali setelah unduh):

```powershell
Unblock-File -Path ".\aktifitasku-v2.1.261231.ps1"
```

3. Jalankan skrip:

```powershell
.\aktifitasku-v2.1.261231.ps1
```

---

### Cara Penggunaan

Setelah dijalankan, aplikasi aktif di **Terminal** dan **System Tray** (pojok kanan bawah taskbar Windows).

#### 1. Mencatat Aktifitas (Popup Dialog)
- Popup **Pencatat Timesheet** muncul otomatis sesuai interval aktif (default **15 menit**).
- Anda juga dapat memunculkan popup kapan saja dengan **klik ganda (double-click)** ikon Aktifitasku di System Tray, atau melalui menu klik kanan **Catat Aktifitas Sekarang**.
- Pilih atau ketik **Klien / Kategori** dan **Kegiatan** yang sedang dikerjakan:
  - Kedua kolom menyimpan **5 riwayat terakhir** secara otomatis dari `ActivityLog.csv` (default awal kategori: `NamaKlien`, `internal`, `Istirahat`).
  - Gunakan **`Ctrl+A`** pada kolom input untuk memilih seluruh teks dengan cepat.
  - Tekan **`Enter`** atau klik **Simpan** untuk mencatat aktifitas.
- Penanda pemisah `--- Ganti Hari ---` otomatis ditambahkan saat tanggal berganti.

#### 2. Menu Klik Kanan System Tray

Klik kanan ikon **Aktifitasku** di System Tray untuk mengakses seluruh kontrol aplikasi:

| Menu | Fungsi |
| --- | --- |
| **Catat Aktifitas Sekarang** | Membuka popup pencatat aktifitas secara langsung (sama seperti klik ganda ikon tray). |
| **Jeda Timer / Lanjutkan Timer** | Menjeda sementara popup otomatis (misalnya saat rapat/istirahat) lalu melanjutkannya kembali. Status dijeda ditampilkan di tooltip ikon tray. |
| **Ubah Interval (X menit)** | Mengubah jeda popup secara langsung tanpa restart: pilih preset cepat (**5**, **10**, **15**, **30**, **60 menit**) atau **Kustom...** (`1`–`1440` menit). Perubahan otomatis tersimpan di `config.json`. |
| **Buka Rekap Timesheet** | Membuat sekaligus menampilkan jendela tabel rekap rentang waktu per aktifitas. |
| **Sembunyikan / Tampilkan Terminal** | Menyembunyikan jendela terminal dari taskbar agar berjalan senyap di System Tray, atau menampilkannya kembali untuk melihat log siklus. |
| **Keluar** | Menghentikan timer, menutup jendela aplikasi yang terbuka, dan keluar dengan bersih. |

#### 3. Mengubah Interval Popup
1. Klik kanan ikon **Aktifitasku** di System Tray → pilih submenu **Ubah Interval**.
2. Pilih salah satu preset cepat (**5**, **10**, **15**, **30**, atau **60 menit**) — interval aktif ditandai ikon centang.
3. Atau pilih **Kustom...** untuk memasukkan durasi bebas antara **`1` sampai `1440` menit** (tekan `Enter` untuk menyimpan atau `Esc` untuk batal).
4. Perubahan langsung berlaku (tetap menghormati kondisi timer dijeda atau popup yang sedang terbuka) dan otomatis disimpan ke `config.json` agar diingat saat aplikasi dijalankan kembali.

#### 4. Rekap Timesheet
1. Klik kanan ikon **Aktifitasku** di System Tray → pilih **Buka Rekap Timesheet**.
2. Aplikasi mengelompokkan catatan berurutan yang sama menjadi rentang **`Jam Mulai`** – **`Jam Akhir`** dan menyimpannya ke `RekapActivityLog.csv`.
3. Di jendela **Hasil Rekap Timesheet**, Anda dapat:
   - Menggunakan kolom **Cari / Filter** (dan tombol **Reset**) untuk menyaring berdasarkan tanggal, kategori, atau kegiatan.
   - Memilih satu atau banyak baris lalu menyalinnya (`Ctrl+C`, otomatis menyertakan header kolom).
   - Klik **Refresh** untuk memuat ulang catatan terbaru.
   - Klik **Buka Rekap CSV** untuk membuka file `RekapActivityLog.csv` langsung di aplikasi spreadsheet (seperti Excel).

---

### File yang Dihasilkan

Seluruh file data disimpan secara portabel di folder yang sama dengan lokasi skrip:

- **`ActivityLog.csv`** — Log mentah seluruh aktifitas (`Tanggal,Waktu,Kategori,Kegiatan`) dalam mode *append*.
- **`RekapActivityLog.csv`** — Hasil rekap rentang waktu (`Tanggal,Jam Mulai,Jam Akhir,Kategori,Kegiatan`).
- **`config.json`** — Pengaturan interval popup tersimpan otomatis saat diubah melalui System Tray (contoh: `{"intervalMenit": 30}`).

### Catatan & Tips

- **Upgrade dari versi sebelumnya (`v2.0` → `v2.1`)**: Cukup hapus file `aktifitasku-v2.0.xxxxxx.ps1` lama di folder kerja Anda lalu salin `aktifitasku-v2.1.261231.ps1`. File `ActivityLog.csv` lama tetap sepenuhnya kompatibel.
- **Mulai langsung tanpa jendela terminal**: Ubah `$sembunyikanTerminal = $true` pada bagian `# --- KONFIGURASI ---` di dalam skrip `.ps1`.

---

### Tangkapan Layar

***Gambar 1***

<img width="855" height="300" alt="image" src="https://github.com/user-attachments/assets/fe1e493f-7bfa-4dd4-b359-27c34a8e1def" />

***Gambar 2***

<img width="717" height="387" alt="image" src="https://github.com/user-attachments/assets/e0c0be8b-6f6a-4c06-bf1b-0eb850f7cd1e" />
