Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- KONFIGURASI ---
$intervalMenit = 15
$sembunyikanTerminal = $false
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$logFile = Join-Path -Path $scriptDir -ChildPath "ActivityLog.csv"
$global:history = @()
$global:kategoriHistory = @()
$script:lastLoggedDate = $null
$script:popupTerbuka = $false
$script:timerDijeda = $false
$script:terminalTersembunyi = $sembunyikanTerminal

# Membuat file CSV beserta header-nya jika belum ada atau kosong (4 Kolom)
if (-Not (Test-Path $logFile) -or (Get-Item $logFile).Length -eq 0) {
    "Tanggal,Waktu,Kategori,Kegiatan" | Out-File -FilePath $logFile -Encoding utf8
} else {
    # Membaca histori dari CSV saat skrip pertama kali dijalankan (kompatibel urutan lama & append baru)
    $csvData = Import-Csv -Path $logFile -ErrorAction SilentlyContinue
    if ($csvData) {
        $validRows = @($csvData | Where-Object {
            $_.Tanggal -match "^\d{4}-\d{2}-\d{2}$" -and
            $_.Kegiatan -notmatch "--- Ganti Hari ---"
        } | Sort-Object -Property Tanggal, Waktu -Descending)

        if ($validRows.Count -gt 0) {
            $script:lastLoggedDate = $validRows[0].Tanggal

            $allKategori = @($validRows | ForEach-Object { $_.Kategori } | Where-Object {
                $_ -notmatch "----------" -and ![string]::IsNullOrWhiteSpace($_)
            })
            $global:kategoriHistory = @($allKategori | Select-Object -Unique | Select-Object -First 5)

            $allActivities = @($validRows | ForEach-Object { $_.Kegiatan } | Where-Object {
                $_ -notmatch "--- Ganti Hari ---" -and ![string]::IsNullOrWhiteSpace($_)
            })
            $global:history = @($allActivities | Select-Object -Unique | Select-Object -First 5)
        }
    }
}

if ($global:kategoriHistory.Count -eq 0) { $global:kategoriHistory = @("bmri", "bsi", "internal", "Istirahat") }
if ($global:history.Count -eq 0) { $global:history = @("Sedang bekerja...") }

# Helper opsional untuk menyembunyikan/menampilkan jendela terminal dari taskbar
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AktifitaskuConsoleHelper {
    [DllImport("kernel32.dll")]
    public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
"@ -ErrorAction SilentlyContinue

function Set-TerminalVisible {
    param([bool]$Visible)
    if ("AktifitaskuConsoleHelper" -as [type]) {
        $consolePtr = [AktifitaskuConsoleHelper]::GetConsoleWindow()
        if ($consolePtr -ne [IntPtr]::Zero) {
            $cmdShow = if ($Visible) { 5 } else { 0 }
            [AktifitaskuConsoleHelper]::ShowWindow($consolePtr, $cmdShow) | Out-Null
        }
    }
}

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
        # Normalkan newline dan spasi tepi agar grouping RekapTimesheet.ps1 konsisten;
        # koma dan kutip tetap aman karena ditulis dengan Export-Csv standar.
        $kategoriSafe = ($comboKategori.Text -replace "[\r\n]+", " ").Trim()
        $activitySafe = ($comboKegiatan.Text -replace "[\r\n]+", " ").Trim()

        if (-not [string]::IsNullOrWhiteSpace($kategoriSafe)) {
            if ($global:kategoriHistory -contains $kategoriSafe) {
                $global:kategoriHistory = @($kategoriSafe) + @($global:kategoriHistory | Where-Object { $_ -ne $kategoriSafe })
            } else {
                $global:kategoriHistory = @($kategoriSafe) + $global:kategoriHistory
            }
            if ($global:kategoriHistory.Count -gt 5) { $global:kategoriHistory = $global:kategoriHistory[0..4] }
        }

        if (-not [string]::IsNullOrWhiteSpace($activitySafe)) {
            if ($global:history -contains $activitySafe) {
                $global:history = @($activitySafe) + @($global:history | Where-Object { $_ -ne $activitySafe })
            } else {
                $global:history = @($activitySafe) + $global:history
            }
            if ($global:history.Count -gt 5) { $global:history = $global:history[0..4] }
        }

        $date = (Get-Date).ToString("yyyy-MM-dd")
        $time = (Get-Date).ToString("HH:mm:ss")

        $rowsToAppend = @()
        if (-not [string]::IsNullOrWhiteSpace($script:lastLoggedDate) -and $script:lastLoggedDate -ne $date) {
            $rowsToAppend += [PSCustomObject]@{
                Tanggal  = "----------"
                Waktu    = "----------"
                Kategori = "----------"
                Kegiatan = "--- Ganti Hari ---"
            }
        }

        $rowsToAppend += [PSCustomObject]@{
            Tanggal  = $date
            Waktu    = $time
            Kategori = $kategoriSafe
            Kegiatan = $activitySafe
        }

        $rowsToAppend | Export-Csv -Path $logFile -Append -NoTypeInformation -Encoding utf8
        $script:lastLoggedDate = $date

        $form.Close()
    })
    $form.Controls.Add($saveButton)

    $form.AcceptButton = $saveButton
    $form.Add_Shown({ $form.Activate() })
    try {
        $form.ShowDialog() | Out-Null
    } finally {
        $form.Dispose()
    }
}

Write-Host "======================================================"
Write-Host " Aplikasi Pencatat Timesheet (v2.0) berjalan..."
Write-Host " Popup akan muncul setiap $intervalMenit menit."
Write-Host " Log disimpan di: $logFile (Append mode)"
Write-Host " Ikon aktif di System Tray (klik kanan untuk menu)."
Write-Host "======================================================"

$appContext = New-Object System.Windows.Forms.ApplicationContext

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = $intervalMenit * 60 * 1000

$notifyIcon = New-Object System.Windows.Forms.NotifyIcon
$notifyIcon.Icon = [System.Drawing.SystemIcons]::Application
$notifyIcon.Text = "Aktifitasku v2.0 - Pencatat Timesheet"
$notifyIcon.Visible = $true

$contextMenu = New-Object System.Windows.Forms.ContextMenuStrip
$menuCatat = $contextMenu.Items.Add("Catat Aktivitas Sekarang")
$menuJeda = $contextMenu.Items.Add("Jeda Timer")
$menuBukaLog = $contextMenu.Items.Add("Buka ActivityLog.csv")
$menuTerminal = $contextMenu.Items.Add($(if ($script:terminalTersembunyi) { "Tampilkan Terminal" } else { "Sembunyikan Terminal" }))
$contextMenu.Items.Add("-") | Out-Null
$menuKeluar = $contextMenu.Items.Add("Keluar")
$notifyIcon.ContextMenuStrip = $contextMenu

function Jalankan-SiklusPopup {
    if ($script:popupTerbuka) { return }
    $script:popupTerbuka = $true
    $timer.Stop()
    try {
        Tampilkan-Popup
    } finally {
        $script:popupTerbuka = $false
        if (-not $script:timerDijeda) {
            $waktuBerikutnya = (Get-Date).AddMinutes($intervalMenit).ToString("HH:mm:ss")
            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Siklus $intervalMenit menit dimulai. Popup selanjutnya sekitar pukul $waktuBerikutnya..."
            $timer.Start()
        }
    }
}

$menuCatat.Add_Click({ Jalankan-SiklusPopup })
$notifyIcon.Add_DoubleClick({ Jalankan-SiklusPopup })

$menuJeda.Add_Click({
    $script:timerDijeda = -not $script:timerDijeda
    if ($script:timerDijeda) {
        $timer.Stop()
        $menuJeda.Text = "Lanjutkan Timer"
        $notifyIcon.Text = "Aktifitasku v2.0 (Dijeda)"
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Timer dijeda."
    } else {
        $menuJeda.Text = "Jeda Timer"
        $notifyIcon.Text = "Aktifitasku v2.0 - Pencatat Timesheet"
        $waktuBerikutnya = (Get-Date).AddMinutes($intervalMenit).ToString("HH:mm:ss")
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Timer dilanjutkan. Popup selanjutnya sekitar pukul $waktuBerikutnya..."
        $timer.Start()
    }
})

$menuBukaLog.Add_Click({
    if (Test-Path $logFile) {
        Start-Process -FilePath $logFile
    }
})

$menuTerminal.Add_Click({
    $script:terminalTersembunyi = -not $script:terminalTersembunyi
    Set-TerminalVisible (-not $script:terminalTersembunyi)
    $menuTerminal.Text = if ($script:terminalTersembunyi) { "Tampilkan Terminal" } else { "Sembunyikan Terminal" }
})

$menuKeluar.Add_Click({
    $timer.Stop()
    $timer.Dispose()
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
    $appContext.ExitThread()
})

if ($sembunyikanTerminal) {
    Set-TerminalVisible $false
    $notifyIcon.ShowBalloonTip(3000, "Aktifitasku", "Berjalan di System Tray (interval $intervalMenit menit). Klik kanan ikon untuk menu.", [System.Windows.Forms.ToolTipIcon]::Info)
}

$waktuMulai = (Get-Date).ToString("HH:mm:ss")
$waktuBerikutnya = (Get-Date).AddMinutes($intervalMenit).ToString("HH:mm:ss")
Write-Host "[$waktuMulai] Siklus perhitungan $intervalMenit menit dimulai."
Write-Host "           Popup selanjutnya diperkirakan muncul pukul $waktuBerikutnya..."
Write-Host "------------------------------------------------------"

$timer.Add_Tick({ Jalankan-SiklusPopup })
$timer.Start()

try {
    [System.Windows.Forms.Application]::Run($appContext)
} finally {
    $timer.Stop()
    $timer.Dispose()
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
}