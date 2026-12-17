# Aktifitasku
## Pencatat aktivitas untuk data pengisian timesheet


### Cara Menjalankan (Direkomendasikan)

1. Buat atau pilih folder di mana saja (misalnya `C:\aktifitasku` atau `D:\Tools\aktifitasku`).
2. Copy file `aktifitasku-v2.0.yymmdd.ps1` (versi terbaru) dan `aktifitasku.bat` ke folder tersebut.
3. Klik ganda `aktifitasku.bat` (atau jalankan `aktifitasku.bat` dari Command Prompt / PowerShell) tanpa perlu menjalankan `Unblock-File` atau mengubah `ExecutionPolicy`.

### Cara Manual via PowerShell

Jika ingin menjalankan file `.ps1` secara langsung:

1. Buka PowerShell prompt di folder tempat skrip disimpan.
2. Jalankan perintah:

    *Unblock-File -Path ".\aktifitasku-v2.0.yymmdd.ps1"*

3. Jalankan skrip:

    *.\aktifitasku-v2.0.yymmdd.ps1*

Aplikasi akan berjalan di Terminal dan System Tray; setiap 15 menit, sebuah popup dialog akan tampil.
File hasilnya (`ActivityLog.csv`) otomatis disimpan di folder yang sama dengan lokasi skrip berada.

### Rekap Timesheet

Klik kanan ikon **Aktifitasku** di System Tray lalu pilih **Buka Rekap Timesheet** untuk membuat sekaligus melihat tabel rekap rentang waktu per aktivitas (dilengkapi pencarian/filter dan tombol buka `RekapActivityLog.csv`). Fitur ini sudah terintegrasi langsung di `aktifitasku-v2.0.yymmdd.ps1`.

***Gambar 1***

<img width="1174" height="383" alt="Gambar 1" src="https://github.com/user-attachments/assets/0cd38c48-2347-41e2-9eac-f9fa80193aea" />


***Gambar 2***

<img width="725" height="284" alt="Gambar 2" src="https://github.com/user-attachments/assets/51f8e331-4757-4192-bbe5-7be576726573" />

