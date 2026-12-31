# Aktifitasku
## Pencatat aktifitas untuk data pengisian timesheet


### Cara Menjalankan (Direkomendasikan)

1. Buat atau pilih folder di mana saja (misalnya `C:\aktifitasku` atau `D:\Tools\aktifitasku`).
2. Copy file `aktifitasku-v2.1.yymmdd.ps1` (versi terbaru) dan `aktifitasku.bat` ke folder tersebut.
3. Klik ganda `aktifitasku.bat` (atau jalankan `aktifitasku.bat` dari Command Prompt / PowerShell) tanpa perlu menjalankan `Unblock-File` atau mengubah `ExecutionPolicy`.

### Cara Manual via PowerShell

Jika ingin menjalankan file `.ps1` secara langsung:

1. Buka PowerShell prompt di folder tempat skrip disimpan.
2. Jalankan perintah:

    *Unblock-File -Path ".\aktifitasku-v2.1.yymmdd.ps1"*

3. Jalankan skrip:

    *.\aktifitasku-v2.1.yymmdd.ps1*

Aplikasi akan berjalan di Terminal dan System Tray; secara default setiap 15 menit, sebuah popup dialog akan tampil.
File hasilnya (`ActivityLog.csv`) otomatis disimpan di folder yang sama dengan lokasi skrip berada.

### Mengubah Interval Popup

Klik kanan ikon **Aktifitasku** di System Tray lalu pilih submenu **Ubah Interval**:
- Pilih salah satu preset cepat (**5**, **10**, **15**, **30**, atau **60 menit**), atau
- Pilih **Kustom...** untuk memasukkan durasi interval bebas (`1` - `1440` menit).

Perubahan interval langsung berlaku tanpa perlu restart aplikasi dan otomatis disimpan di `config.json` (di folder yang sama dengan skrip) agar tetap diingat saat aplikasi dijalankan kembali.

### Rekap Timesheet

Klik kanan ikon **Aktifitasku** di System Tray lalu pilih **Buka Rekap Timesheet** untuk membuat sekaligus melihat tabel rekap rentang waktu per aktifitas (dilengkapi pencarian/filter dan tombol **Buka Rekap CSV** untuk membuka `RekapActivityLog.csv`). Fitur ini sudah terintegrasi langsung di `aktifitasku-v2.1.yymmdd.ps1`.

***Gambar 1***

<img width="855" height="300" alt="image" src="https://github.com/user-attachments/assets/fe1e493f-7bfa-4dd4-b359-27c34a8e1def" />

***Gambar 2***

<img width="717" height="387" alt="image" src="https://github.com/user-attachments/assets/e0c0be8b-6f6a-4c06-bf1b-0eb850f7cd1e" />


