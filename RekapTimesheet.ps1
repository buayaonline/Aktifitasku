# --- KONFIGURASI ---
# $logFile = "$env:USERPROFILE\Documents\ActivityLog.csv"
# $rekapFile = "$env:USERPROFILE\Documents\RekapActivityLog.csv"
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$logFile = Join-Path -Path $scriptDir -ChildPath "ActivityLog.csv"
$rekapFile = Join-Path -Path $scriptDir -ChildPath "RekapActivityLog.csv"

Write-Host "Membaca file $logFile..."

if (-Not (Test-Path $logFile)) {
    Write-Host "File log tidak ditemukan!" -ForegroundColor Red
    Exit
}

# 1. Membaca CSV dan membuang baris separator/ganti hari dari log mentah
$rawData = Import-Csv -Path $logFile | Where-Object { 
    $_.Tanggal -match "\d{4}-\d{2}-\d{2}" -and 
    $_.Kegiatan -notmatch "--- Ganti Hari ---" 
}

# 2. Mengurutkan data dari yang paling lama ke paling baru (Kronologis) untuk di-grouping
$sortedData = $rawData | Sort-Object -Property Tanggal, Waktu

$rekapData = @()
$lastItem = $null

# 3. Proses Pengelompokan (Grouping) berurutan
foreach ($row in $sortedData) {
    if ($lastItem -eq $null) {
        $lastItem = [PSCustomObject]@{
            Tanggal = $row.Tanggal
            'Jam Mulai' = $row.Waktu
            'Jam Akhir' = $row.Waktu
            Kategori = $row.Kategori
            Kegiatan = $row.Kegiatan
        }
    } else {
        if ($row.Tanggal -eq $lastItem.Tanggal -and $row.Kategori -eq $lastItem.Kategori -and $row.Kegiatan -eq $lastItem.Kegiatan) {
            $lastItem.'Jam Akhir' = $row.Waktu
        } else {
            $rekapData += $lastItem
            $lastItem = [PSCustomObject]@{
                Tanggal = $row.Tanggal
                'Jam Mulai' = $row.Waktu
                'Jam Akhir' = $row.Waktu
                Kategori = $row.Kategori
                Kegiatan = $row.Kegiatan
            }
        }
    }
}

if ($lastItem -ne $null) {
    $rekapData += $lastItem
}

# 4. Mengurutkan hasil akhir dari yang terbaru ke terlama
$rekapData = $rekapData | Sort-Object -Property Tanggal, 'Jam Mulai' -Descending

# 5. [BARU] Menyisipkan penanda pergantian hari
$rekapDenganSeparator = @()
$tanggalSebelumnya = $null

foreach ($baris in $rekapData) {
    # Jika tanggal pada baris saat ini berbeda dengan tanggal baris di atasnya
    if ($tanggalSebelumnya -ne $null -and $baris.Tanggal -ne $tanggalSebelumnya) {
        $rekapDenganSeparator += [PSCustomObject]@{
            Tanggal = "----------"
            'Jam Mulai' = "----------"
            'Jam Akhir' = "----------"
            Kategori = "----------"
            Kegiatan = "--- Ganti Hari ---"
        }
    }
    $rekapDenganSeparator += $baris
    $tanggalSebelumnya = $baris.Tanggal
}

# 6. Menyimpan hasil rekap yang sudah disisipi separator ke file CSV baru
$rekapDenganSeparator | Export-Csv -Path $rekapFile -NoTypeInformation -Encoding utf8

Write-Host "Selesai! Hasil rekap telah disimpan di:" -ForegroundColor Green
Write-Host $rekapFile

# 7. Menampilkan hasil rekap dalam bentuk tabel interaktif (UI)
$rekapDenganSeparator | Out-GridView -Title "Hasil Rekap Timesheet"
