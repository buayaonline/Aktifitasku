# Changelog

Semua perubahan penting pada proyek **Aktifitasku** dicatat di dokumen ini.

## [v2.1.261231] - 2026-12-31

### Ditambahkan
- **`aktifitasku-v2.1.261231.ps1`**: menggantikan `aktifitasku-v2.0.261217.ps1` dengan fitur pengaturan interval popup langsung dari System Tray.
- **Submenu `Ubah Interval` di System Tray**: menambahkan pilihan preset cepat (`5`, `10`, `15`, `30`, `60` menit) dengan penanda centang aktif, serta opsi **`Kustom...`** yang membuka dialog input angka (`1`–`1440` menit) dengan validasi.
- **Persistensi konfigurasi (`config.json`)**: perubahan interval otomatis disimpan ke `config.json` di folder skrip dan dimuat kembali saat aplikasi dijalankan (dengan fallback aman ke default `15` menit jika file tidak ada atau tidak valid).

### Diubah
- **Pembaruan timer & status tray dinamis**: mengubah interval langsung memperbarui `WinForms.Timer`, tooltip ikon System Tray (`Aktifitasku v2.1 - Interval X menit` / status dijeda), label menu `Ubah Interval (X menit)`, log terminal, dan notifikasi balon saat terminal disembunyikan, tanpa mengganggu status jeda atau popup yang sedang terbuka.
- **`README.md`**: diperbarui ke referensi `v2.1` dan menambahkan dokumentasi submenu **Ubah Interval** serta file `config.json`.

---

## [v2.0.261217] - 2026-12-17

### Ditambahkan
- **`aktifitasku-v2.0.261217.ps1`**: rilis utama `v2.0` dengan path portabel, penulisan CSV append-only, integrasi System Tray, dan fitur rekap timesheet bawaan.
- **`aktifitasku.bat`**: launcher otomatis yang mendeteksi skrip `aktifitasku-*.ps1` terbaru di folder yang sama dan menjalankannya dengan `-NoProfile -ExecutionPolicy Bypass` tanpa perlu menjalankan `Unblock-File` manual.
- **Fitur Rekap Timesheet terintegrasi (`Buka Rekap Timesheet`)**: fitur rekap digabungkan langsung ke `aktifitasku-v2.0.261217.ps1` (mengelompokkan rentang `Jam Mulai` - `Jam Akhir`, mengekspor `RekapActivityLog.csv`, serta menampilkannya dalam tabel interaktif `DataGridView` lengkap dengan filter pencarian, tombol *Refresh*, dan *Buka Rekap CSV*).
- **System Tray (`NotifyIcon`) & `WinForms.Timer`**: menggantikan loop blocking `Start-Sleep` dengan menu klik kanan (*Catat Aktifitas Sekarang*, *Jeda/Lanjutkan Timer*, *Buka Rekap Timesheet*, *Sembunyikan/Tampilkan Terminal*, dan *Keluar*), double-click ikon tray untuk membuka popup langsung, serta opsi `$sembunyikanTerminal`.
- **Ikon Aplikasi Kustom (Embedded `.ico`)**: menyematkan ikon Aktifitasku multi-resolusi (`16×16`, `32×32`, `48×48`) dalam format Base64 langsung di dalam `aktifitasku-v2.0.261217.ps1` untuk System Tray, jendela popup, dan jendela rekap timesheet.

### Diubah
- **Path portabel (`$PSScriptRoot`)**: lokasi `ActivityLog.csv` dan `RekapActivityLog.csv` pada `aktifitasku-v2.0.261217.ps1` tidak lagi hardcoded ke `C:\aktifitasku`, melainkan mengikuti lokasi folder tempat skrip disimpan.
- **Penulisan CSV lebih cepat & aman**: mengganti pola baca-tulis ulang seluruh file (`Get-Content` / `Set-Content`) menjadi append O(1) dengan `Export-Csv -Append -NoTypeInformation -Encoding utf8`, sambil tetap menyisipkan penanda `--- Ganti Hari ---` saat tanggal berganti.
- **Sanitasi input untuk kompatibilitas rekap**: menghapus `.Replace(",", " ")` agar koma dan tanda kutip tersimpan valid via `Export-Csv`, serta menormalkan *newline* dan spasi tepi (`.Trim()`) agar pengelompokan aktifitas konsisten.
- **Pembacaan histori startup**: mengurutkan entri valid berdasarkan `Tanggal, Waktu` menurun agar 5 histori dropdown terbaru tetap akurat untuk log format lama maupun baru.
- **`README.md`**: diperbarui untuk mendokumentasikan folder portabel, penggunaan `aktifitasku.bat`, referensi `v2.0`, dan menu **Buka Rekap Timesheet**.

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
- **`aktifitasku-v1.0.260702.ps1`**: rilis awal pencatat aktifitas timesheet untuk Windows dengan popup dialog setiap 15 menit, histori dropdown 5 entri terakhir, penanda pergantian hari (`--- Ganti Hari ---`), dan ekspor ke `ActivityLog.csv`.
