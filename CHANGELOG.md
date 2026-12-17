# Changelog

Semua perubahan penting pada proyek **Aktifitasku** dicatat di dokumen ini.

## [v2.0.261217] - 2026-12-17

### Ditambahkan
- **`aktifitasku-v2.0.261217.ps1`**: rilis utama `v2.0` dengan path portabel, penulisan CSV append-only, dan integrasi System Tray.
- **`aktifitasku.bat`**: launcher otomatis yang mendeteksi skrip `aktifitasku-*.ps1` terbaru di folder yang sama dan menjalankannya dengan `-NoProfile -ExecutionPolicy Bypass` tanpa perlu menjalankan `Unblock-File` manual.
- **`RekapTimesheet.ps1`**: disertakan resmi dalam satu rilis yang sama untuk merekap `ActivityLog.csv` menjadi rentang waktu (`Jam Mulai` - `Jam Akhir`) per aktivitas ke `RekapActivityLog.csv` dan menampilkannya lewat `Out-GridView`.
- **System Tray (`NotifyIcon`) & `WinForms.Timer`**: menggantikan loop blocking `Start-Sleep` dengan menu klik kanan (*Catat Aktivitas Sekarang*, *Jeda/Lanjutkan Timer*, *Buka ActivityLog.csv*, *Sembunyikan/Tampilkan Terminal*, dan *Keluar*), double-click ikon tray untuk membuka popup langsung, serta opsi `$sembunyikanTerminal`.

### Diubah
- **Path portabel (`$PSScriptRoot`)**: lokasi `ActivityLog.csv` pada `aktifitasku-v2.0.261217.ps1` serta `ActivityLog.csv` dan `RekapActivityLog.csv` pada `RekapTimesheet.ps1` tidak lagi hardcoded ke `C:\aktifitasku`, melainkan mengikuti lokasi folder tempat skrip disimpan.
- **Penulisan CSV lebih cepat & aman**: mengganti pola baca-tulis ulang seluruh file (`Get-Content` / `Set-Content`) menjadi append O(1) dengan `Export-Csv -Append -NoTypeInformation -Encoding utf8`, sambil tetap menyisipkan penanda `--- Ganti Hari ---` saat tanggal berganti.
- **Sanitasi input untuk kompatibilitas `RekapTimesheet.ps1`**: menghapus `.Replace(",", " ")` agar koma dan tanda kutip tersimpan valid via `Export-Csv`, serta menormalkan *newline* dan spasi tepi (`.Trim()`) agar pengelompokan aktivitas konsisten.
- **Pembacaan histori startup**: mengurutkan entri valid berdasarkan `Tanggal, Waktu` menurun agar 5 histori dropdown terbaru tetap akurat untuk log format lama maupun baru.
- **`README.md`**: diperbarui untuk mendokumentasikan folder portabel, penggunaan `aktifitasku.bat`, referensi `v2.0`, dan panduan `RekapTimesheet.ps1`.

---

## [v1.0.260813] - 2026-08-14

### Ditambahkan
- **`aktifitasku-v1.0.260813.ps1`**: dukungan shortcut `Ctrl+A` (*Select All*) pada kolom input `Klien / Kategori` dan `Kegiatan`.

---

## [v1.0.260722] - 2026-07-24

### Ditambahkan
- **`aktifitasku-v1.0.260722.ps1`**: penambahan input `Klien / Kategori` yang terpisah dari input `Kegiatan`, sehingga format `ActivityLog.csv` menjadi 4 kolom (`Tanggal,Waktu,Kategori,Kegiatan`).

---

## [v1.0.260702] - 2026-07-02

### Ditambahkan
- **`aktifitasku-v1.0.260702.ps1`**: rilis awal pencatat aktivitas timesheet untuk Windows dengan popup dialog setiap 15 menit, histori dropdown 5 entri terakhir, penanda pergantian hari (`--- Ganti Hari ---`), dan ekspor ke `ActivityLog.csv`.
