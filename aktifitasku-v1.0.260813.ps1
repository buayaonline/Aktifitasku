Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- KONFIGURASI ---
$intervalMenit = 15
$logFile = "C:\aktifitasku\ActivityLog.csv"
$global:history = @()
$global:kategoriHistory = @()

# Membuat file CSV beserta header-nya jika belum ada (4 Kolom)
if (-Not (Test-Path $logFile)) {
    "Tanggal,Waktu,Kategori,Kegiatan" | Out-File -FilePath $logFile -Encoding utf8
} else {
    # Membaca histori dari CSV saat skrip pertama kali dijalankan
    $csvData = Import-Csv -Path $logFile -ErrorAction SilentlyContinue
    if ($csvData) {
        if ($csvData.Kategori) {
            $allKategori = @($csvData.Kategori) | Where-Object { $_ -notmatch "----------" -and ![string]::IsNullOrWhiteSpace($_) }
            $global:kategoriHistory = @($allKategori | Select-Object -Unique | Select-Object -First 5)
        }
        if ($csvData.Kegiatan) {
            $allActivities = @($csvData.Kegiatan) | Where-Object { $_ -notmatch "--- Ganti Hari ---" -and ![string]::IsNullOrWhiteSpace($_) }
            $global:history = @($allActivities | Select-Object -Unique | Select-Object -First 5)
        }
    }
}

if ($global:kategoriHistory.Count -eq 0) { $global:kategoriHistory = @("bmri", "bsi", "internal", "Istirahat") }
if ($global:history.Count -eq 0) { $global:history = @("Sedang bekerja...") }

function Tampilkan-Popup {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Pencatat Timesheet"
    $form.Size = New-Object System.Drawing.Size(600,320)
    $form.StartPosition = 'CenterScreen'
    $form.TopMost = $true
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false

    $besarFont = New-Object System.Drawing.Font("Segoe UI", 16)

    # ================== BAGIAN KATEGORI ==================
    $labelKategori = New-Object System.Windows.Forms.Label
    $labelKategori.Location = New-Object System.Drawing.Point(20,15)
    $labelKategori.Size = New-Object System.Drawing.Size(540,30)
    $labelKategori.Font = $besarFont
    $labelKategori.Text = "Klien / Kategori:"
    $form.Controls.Add($labelKategori)

    $comboKategori = New-Object System.Windows.Forms.ComboBox
    $comboKategori.Location = New-Object System.Drawing.Point(20,50)
    $comboKategori.Size = New-Object System.Drawing.Size(540,40)
    $comboKategori.Font = $besarFont
    $comboKategori.DropDownStyle = 'DropDown'
    $comboKategori.Items.AddRange($global:kategoriHistory)
    if ($global:kategoriHistory.Count -gt 0) { $comboKategori.Text = $global:kategoriHistory[0] }
    
    # [BARU] Menambahkan fungsi Ctrl+A pada Kategori
    $comboKategori.Add_KeyDown({
        if ($_.Control -and $_.KeyCode -eq 'A') {
            $comboKategori.SelectAll()
            $_.Handled = $true
            $_.SuppressKeyPress = $true
        }
    })
    $form.Controls.Add($comboKategori)

    # ================== BAGIAN KEGIATAN ==================
    $labelKegiatan = New-Object System.Windows.Forms.Label
    $labelKegiatan.Location = New-Object System.Drawing.Point(20,110)
    $labelKegiatan.Size = New-Object System.Drawing.Size(540,30)
    $labelKegiatan.Font = $besarFont
    $labelKegiatan.Text = "Apa yang sedang Anda kerjakan?"
    $form.Controls.Add($labelKegiatan)

    $comboKegiatan = New-Object System.Windows.Forms.ComboBox
    $comboKegiatan.Location = New-Object System.Drawing.Point(20,145)
    $comboKegiatan.Size = New-Object System.Drawing.Size(540,40)
    $comboKegiatan.Font = $besarFont
    $comboKegiatan.DropDownStyle = 'DropDown'
    $comboKegiatan.Items.AddRange($global:history)
    if ($global:history.Count -gt 0) { $comboKegiatan.Text = $global:history[0] }
    
    # [BARU] Menambahkan fungsi Ctrl+A pada Kegiatan
    $comboKegiatan.Add_KeyDown({
        if ($_.Control -and $_.KeyCode -eq 'A') {
            $comboKegiatan.SelectAll()
            $_.Handled = $true
            $_.SuppressKeyPress = $true
        }
    })
    $form.Controls.Add($comboKegiatan)

    # ================== TOMBOL SIMPAN ==================
    $saveButton = New-Object System.Windows.Forms.Button
    $saveButton.Location = New-Object System.Drawing.Point(20,205)
    $saveButton.Size = New-Object System.Drawing.Size(120,45)
    $saveButton.Font = $besarFont
    $saveButton.Text = "Simpan"
    
    $saveButton.Add_Click({
        $kategoriSafe = $comboKategori.Text.Replace(",", " ")
        $activitySafe = $comboKegiatan.Text.Replace(",", " ") 
        
        if ($global:kategoriHistory -contains $kategoriSafe) {
            $global:kategoriHistory = @($kategoriSafe) + @($global:kategoriHistory | Where-Object { $_ -ne $kategoriSafe })
        } else {
            $global:kategoriHistory = @($kategoriSafe) + $global:kategoriHistory
        }
        if ($global:kategoriHistory.Count -gt 5) { $global:kategoriHistory = $global:kategoriHistory[0..4] }

        if ($global:history -contains $activitySafe) {
            $global:history = @($activitySafe) + @($global:history | Where-Object { $_ -ne $activitySafe })
        } else {
            $global:history = @($activitySafe) + $global:history
        }
        if ($global:history.Count -gt 5) { $global:history = $global:history[0..4] }
        
        $date = (Get-Date).ToString("yyyy-MM-dd")
        $time = (Get-Date).ToString("HH:mm:ss")
        $barisBaru = "$date,$time,$kategoriSafe,$activitySafe"
        $headerTetap = "Tanggal,Waktu,Kategori,Kegiatan"
        $separator = "----------,----------,----------,--- Ganti Hari ---"

        if (Test-Path $logFile) {
            $semuaBaris = @(Get-Content -Path $logFile)
            $dataLama = $semuaBaris | Where-Object { $_ -match "," -and $_ -notmatch "^Tanggal" }

            $isGantiHari = $false
            if ($dataLama.Count -gt 0) {
                $lastDate = ($dataLama[0] -split ",")[0]
                if (![string]::IsNullOrWhiteSpace($lastDate) -and $lastDate -ne $date -and $lastDate -notmatch "^-") {
                    $isGantiHari = $true
                }
            }

            if ($isGantiHari) {
                $kontenBaru = @($headerTetap, $barisBaru, $separator) + $dataLama
            } else {
                $kontenBaru = @($headerTetap, $barisBaru) + $dataLama
            }
            
            $kontenBaru | Set-Content -Path $logFile -Encoding utf8
        }

        $form.Close()
    })
    $form.Controls.Add($saveButton)

    $form.AcceptButton = $saveButton 
    $form.ShowDialog() | Out-Null
}

Write-Host "======================================================"
Write-Host " Aplikasi Pencatat Timesheet (Versi Pro) berjalan..."
Write-Host " Popup akan muncul setiap $intervalMenit menit."
Write-Host " Log disimpan di: $logFile (Terbaru di atas)"
Write-Host " Tekan CTRL+C di jendela ini untuk menghentikan aplikasi."
Write-Host "======================================================"

while ($true) {
    $waktuMulai = (Get-Date).ToString("HH:mm:ss")
    $waktuBerikutnya = (Get-Date).AddMinutes($intervalMenit).ToString("HH:mm:ss")
    
    Write-Host "[$waktuMulai] Siklus perhitungan $intervalMenit menit dimulai."
    Write-Host "           Popup selanjutnya diperkirakan muncul pukul $waktuBerikutnya..."
    Write-Host "------------------------------------------------------"
    
    Start-Sleep -Seconds ($intervalMenit * 60)
    Tampilkan-Popup
}