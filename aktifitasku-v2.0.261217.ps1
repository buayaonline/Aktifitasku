Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- KONFIGURASI ---
$intervalMenit = 15
$sembunyikanTerminal = $false
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$logFile = Join-Path -Path $scriptDir -ChildPath "ActivityLog.csv"
$rekapFile = Join-Path -Path $scriptDir -ChildPath "RekapActivityLog.csv"
$global:history = @()
$global:kategoriHistory = @()
$script:lastLoggedDate = $null
$script:popupTerbuka = $false
$script:timerDijeda = $false
$script:terminalTersembunyi = $sembunyikanTerminal
$script:rekapForm = $null
$script:rekapGrid = $null
$script:rekapSearchBox = $null
$script:rekapStatusLabel = $null
$script:rekapRows = @()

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

function Buat-DataRekap {
    if (-Not (Test-Path $logFile)) {
        return @()
    }

    $rawData = @(Import-Csv -Path $logFile -ErrorAction SilentlyContinue | Where-Object {
        $_.Tanggal -and ($_.Tanggal.Trim() -match "\d{4}-\d{2}-\d{2}") -and
        $_.Kegiatan -notmatch "--- Ganti Hari ---"
    })

    $sortedData = @($rawData | Sort-Object -Property Tanggal, Waktu)
    $rekapList = New-Object System.Collections.ArrayList
    $lastItem = $null

    foreach ($row in $sortedData) {
        $rowTanggal = if ($row.Tanggal) { $row.Tanggal.Trim() } else { "" }
        $rowWaktu = if ($row.Waktu) { $row.Waktu.Trim() } else { "" }
        $rowKategori = if ($null -ne $row.Kategori) { [string]$row.Kategori } else { "" }
        $rowKegiatan = if ($null -ne $row.Kegiatan) { [string]$row.Kegiatan } else { "" }

        if ($null -eq $lastItem) {
            $lastItem = [PSCustomObject]@{
                Tanggal     = $rowTanggal
                'Jam Mulai' = $rowWaktu
                'Jam Akhir' = $rowWaktu
                Kategori    = $rowKategori
                Kegiatan    = $rowKegiatan
            }
        } else {
            if ($rowTanggal -eq $lastItem.Tanggal -and $rowKategori -eq $lastItem.Kategori -and $rowKegiatan -eq $lastItem.Kegiatan) {
                $lastItem.'Jam Akhir' = $rowWaktu
            } else {
                [void]$rekapList.Add($lastItem)
                $lastItem = [PSCustomObject]@{
                    Tanggal     = $rowTanggal
                    'Jam Mulai' = $rowWaktu
                    'Jam Akhir' = $rowWaktu
                    Kategori    = $rowKategori
                    Kegiatan    = $rowKegiatan
                }
            }
        }
    }

    if ($null -ne $lastItem) {
        [void]$rekapList.Add($lastItem)
    }

    $rekapSorted = @($rekapList.ToArray() | Sort-Object -Property Tanggal, 'Jam Mulai' -Descending)
    $rekapDenganSeparator = New-Object System.Collections.ArrayList
    $tanggalSebelumnya = $null

    foreach ($baris in $rekapSorted) {
        if ($null -ne $tanggalSebelumnya -and $baris.Tanggal -ne $tanggalSebelumnya) {
            [void]$rekapDenganSeparator.Add([PSCustomObject]@{
                Tanggal     = "----------"
                'Jam Mulai' = "----------"
                'Jam Akhir' = "----------"
                Kategori    = "----------"
                Kegiatan    = "--- Ganti Hari ---"
            })
        }
        [void]$rekapDenganSeparator.Add($baris)
        $tanggalSebelumnya = $baris.Tanggal
    }

    $hasil = @($rekapDenganSeparator.ToArray())
    if ($hasil.Count -gt 0) {
        $hasil | Export-Csv -Path $rekapFile -NoTypeInformation -Encoding utf8
    } else {
        "Tanggal,Jam Mulai,Jam Akhir,Kategori,Kegiatan" | Out-File -FilePath $rekapFile -Encoding utf8
    }

    return $hasil
}

function Isi-GridRekap {
    if ($null -eq $script:rekapGrid -or $script:rekapGrid.IsDisposed) { return }
    $script:rekapGrid.Rows.Clear()

    $keyword = ""
    if ($null -ne $script:rekapSearchBox -and -not $script:rekapSearchBox.IsDisposed) {
        $keyword = $script:rekapSearchBox.Text.Trim()
    }

    $jumlahData = 0
    foreach ($r in $script:rekapRows) {
        if ($null -eq $r) { continue }
        $tglStr = [string]$r.Tanggal
        $mulaiStr = [string]$r.'Jam Mulai'
        $akhirStr = [string]$r.'Jam Akhir'
        $katStr = [string]$r.Kategori
        $kegStr = [string]$r.Kegiatan

        $isSeparator = ($kegStr -eq "--- Ganti Hari ---")
        if (-not [string]::IsNullOrEmpty($keyword)) {
            if ($isSeparator) { continue }
            $cocokTanggal = $tglStr.IndexOf($keyword, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            $cocokKategori = $katStr.IndexOf($keyword, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            $cocokKegiatan = $kegStr.IndexOf($keyword, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            if (-not ($cocokTanggal -or $cocokKategori -or $cocokKegiatan)) { continue }
        }

        $rowIdx = $script:rekapGrid.Rows.Add($tglStr, $mulaiStr, $akhirStr, $katStr, $kegStr)
        if ($isSeparator) {
            $script:rekapGrid.Rows[$rowIdx].DefaultCellStyle.BackColor = [System.Drawing.Color]::WhiteSmoke
            $script:rekapGrid.Rows[$rowIdx].DefaultCellStyle.ForeColor = [System.Drawing.Color]::DimGray
        } else {
            $jumlahData++
        }
    }

    if ($null -ne $script:rekapStatusLabel -and -not $script:rekapStatusLabel.IsDisposed) {
        $script:rekapStatusLabel.Text = "$jumlahData entri rekap | Disimpan di: $rekapFile"
    }
}

function Tampilkan-RekapTimesheet {
    if (-Not (Test-Path $logFile)) {
        [System.Windows.Forms.MessageBox]::Show("File ActivityLog.csv belum ditemukan di:`n$logFile", "Rekap Timesheet", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
        return
    }

    $script:rekapRows = @(Buat-DataRekap)

    if ($null -ne $script:rekapForm -and -not $script:rekapForm.IsDisposed) {
        Isi-GridRekap
        if ($script:rekapForm.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
            $script:rekapForm.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        }
        $script:rekapForm.Activate()
        return
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Hasil Rekap Timesheet"
    $form.Size = New-Object System.Drawing.Size(920, 560)
    $form.MinimumSize = New-Object System.Drawing.Size(700, 400)
    $form.StartPosition = 'CenterScreen'
    $uiFont = New-Object System.Drawing.Font("Segoe UI", 10)
    $form.Font = $uiFont

    $topPanel = New-Object System.Windows.Forms.Panel
    $topPanel.Dock = 'Top'
    $topPanel.Height = 46
    $topPanel.Padding = New-Object System.Windows.Forms.Padding(10, 8, 10, 8)

    $lblCari = New-Object System.Windows.Forms.Label
    $lblCari.Text = "Cari / Filter:"
    $lblCari.AutoSize = $true
    $lblCari.Location = New-Object System.Drawing.Point(10, 14)
    $topPanel.Controls.Add($lblCari)

    $searchBox = New-Object System.Windows.Forms.TextBox
    $searchBox.Location = New-Object System.Drawing.Point(100, 10)
    $searchBox.Size = New-Object System.Drawing.Size(280, 26)
    $searchBox.Add_TextChanged({ Isi-GridRekap })
    $topPanel.Controls.Add($searchBox)

    $btnReset = New-Object System.Windows.Forms.Button
    $btnReset.Text = "Reset"
    $btnReset.Location = New-Object System.Drawing.Point(390, 9)
    $btnReset.Size = New-Object System.Drawing.Size(75, 28)
    $btnReset.Add_Click({ $script:rekapSearchBox.Text = "" })
    $topPanel.Controls.Add($btnReset)

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Dock = 'Fill'
    $grid.ReadOnly = $true
    $grid.AllowUserToAddRows = $false
    $grid.AllowUserToDeleteRows = $false
    $grid.AllowUserToResizeRows = $false
    $grid.RowHeadersVisible = $false
    $grid.SelectionMode = 'FullRowSelect'
    $grid.MultiSelect = $true
    $grid.BackgroundColor = [System.Drawing.Color]::White
    $grid.BorderStyle = 'Fixed3D'
    $grid.ClipboardCopyMode = 'EnableAlwaysIncludeHeaderText'

    [void]$grid.Columns.Add("Tanggal", "Tanggal")
    [void]$grid.Columns.Add("Jam Mulai", "Jam Mulai")
    [void]$grid.Columns.Add("Jam Akhir", "Jam Akhir")
    [void]$grid.Columns.Add("Kategori", "Kategori")
    [void]$grid.Columns.Add("Kegiatan", "Kegiatan")
    $grid.Columns[0].Width = 100
    $grid.Columns[1].Width = 85
    $grid.Columns[2].Width = 85
    $grid.Columns[3].Width = 150
    $grid.Columns[4].AutoSizeMode = 'Fill'

    $bottomPanel = New-Object System.Windows.Forms.Panel
    $bottomPanel.Dock = 'Bottom'
    $bottomPanel.Height = 48

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Location = New-Object System.Drawing.Point(10, 15)
    $lblStatus.Size = New-Object System.Drawing.Size(520, 22)
    $lblStatus.Anchor = 'Top, Left, Right'
    $bottomPanel.Controls.Add($lblStatus)

    $btnRefresh = New-Object System.Windows.Forms.Button
    $btnRefresh.Text = "Refresh"
    $btnRefresh.Size = New-Object System.Drawing.Size(85, 30)
    $btnRefresh.Location = New-Object System.Drawing.Point(545, 9)
    $btnRefresh.Anchor = 'Top, Right'
    $btnRefresh.Add_Click({
        $script:rekapRows = @(Buat-DataRekap)
        Isi-GridRekap
    })
    $bottomPanel.Controls.Add($btnRefresh)

    $btnBukaCsv = New-Object System.Windows.Forms.Button
    $btnBukaCsv.Text = "Buka Rekap CSV"
    $btnBukaCsv.Size = New-Object System.Drawing.Size(130, 30)
    $btnBukaCsv.Location = New-Object System.Drawing.Point(640, 9)
    $btnBukaCsv.Anchor = 'Top, Right'
    $btnBukaCsv.Add_Click({
        if (Test-Path $rekapFile) {
            Start-Process -FilePath $rekapFile
        }
    })
    $bottomPanel.Controls.Add($btnBukaCsv)

    $btnTutup = New-Object System.Windows.Forms.Button
    $btnTutup.Text = "Tutup"
    $btnTutup.Size = New-Object System.Drawing.Size(85, 30)
    $btnTutup.Location = New-Object System.Drawing.Point(780, 9)
    $btnTutup.Anchor = 'Top, Right'
    $btnTutup.Add_Click({ $script:rekapForm.Close() })
    $bottomPanel.Controls.Add($btnTutup)

    $form.Controls.Add($grid)
    $form.Controls.Add($topPanel)
    $form.Controls.Add($bottomPanel)

    $script:rekapForm = $form
    $script:rekapGrid = $grid
    $script:rekapSearchBox = $searchBox
    $script:rekapStatusLabel = $lblStatus

    $form.Add_FormClosed({
        $script:rekapForm = $null
        $script:rekapGrid = $null
        $script:rekapSearchBox = $null
        $script:rekapStatusLabel = $null
    })

    Isi-GridRekap
    $form.Show()
    $form.Activate()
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
$menuRekap = $contextMenu.Items.Add("Buka Rekap Timesheet")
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

$menuRekap.Add_Click({ Tampilkan-RekapTimesheet })

$menuTerminal.Add_Click({
    $script:terminalTersembunyi = -not $script:terminalTersembunyi
    Set-TerminalVisible (-not $script:terminalTersembunyi)
    $menuTerminal.Text = if ($script:terminalTersembunyi) { "Tampilkan Terminal" } else { "Sembunyikan Terminal" }
})

$menuKeluar.Add_Click({
    if ($null -ne $script:rekapForm -and -not $script:rekapForm.IsDisposed) {
        $script:rekapForm.Close()
        $script:rekapForm.Dispose()
    }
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
    if ($null -ne $script:rekapForm -and -not $script:rekapForm.IsDisposed) {
        $script:rekapForm.Close()
        $script:rekapForm.Dispose()
    }
    $timer.Stop()
    $timer.Dispose()
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
}