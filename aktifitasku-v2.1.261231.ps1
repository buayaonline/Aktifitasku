<#
.SYNOPSIS
    Aktifitasku v2.1 - Pencatat aktifitas untuk data pengisian timesheet.
.NOTES
    Author : trims@duck.com
    GitHub : https://github.com/buayaonline/Aktifitasku
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- KONFIGURASI ---
$script:defaultIntervalMenit = 15
$script:minIntervalMenit = 1
$script:maxIntervalMenit = 1440
$script:intervalPresets = @(5, 10, 15, 30, 60)
$script:intervalMenit = $script:defaultIntervalMenit
$script:configDimuat = $false
$sembunyikanTerminal = $false
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$configFile = Join-Path -Path $scriptDir -ChildPath "config.json"
$logFile = Join-Path -Path $scriptDir -ChildPath "ActivityLog.csv"
$rekapFile = Join-Path -Path $scriptDir -ChildPath "RekapActivityLog.csv"
$global:history = @()
$global:kategoriHistory = @()
$script:lastLoggedDate = $null
$script:popupTerbuka = $false
$script:dialogIntervalTerbuka = $false
$script:dialogIntervalForm = $null
$script:timerDijeda = $false
$script:terminalTersembunyi = $sembunyikanTerminal
$script:rekapForm = $null
$script:rekapGrid = $null
$script:rekapSearchBox = $null
$script:rekapStatusLabel = $null
$script:rekapRows = @()
$script:menuInterval = $null
$script:menuIntervalPresetItems = @()
$script:menuIntervalKustom = $null

function Muat-Konfigurasi {
    $script:intervalMenit = $script:defaultIntervalMenit
    $script:configDimuat = $false

    if (-not (Test-Path $configFile)) {
        return
    }

    try {
        $rawJson = Get-Content -Path $configFile -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($rawJson)) {
            return
        }
        $cfg = $rawJson | ConvertFrom-Json -ErrorAction Stop
        if ($null -ne $cfg -and $null -ne $cfg.PSObject.Properties['intervalMenit']) {
            $rawVal = $cfg.intervalMenit
            $parsed = 0
            if ($null -ne $rawVal -and [int]::TryParse(
                [string]$rawVal,
                [System.Globalization.NumberStyles]::Integer,
                [System.Globalization.CultureInfo]::InvariantCulture,
                [ref]$parsed
            )) {
                if ($parsed -ge $script:minIntervalMenit -and $parsed -le $script:maxIntervalMenit) {
                    $script:intervalMenit = $parsed
                    $script:configDimuat = $true
                    return
                }
            }
            Write-Host "[PERINGATAN] Nilai intervalMenit di $configFile tidak valid (harus $($script:minIntervalMenit)-$($script:maxIntervalMenit)). Menggunakan default $($script:defaultIntervalMenit) menit."
        }
    } catch {
        Write-Host "[PERINGATAN] Gagal membaca ${configFile}: $($_.Exception.Message). Menggunakan default $($script:defaultIntervalMenit) menit."
    }
}

function Simpan-Konfigurasi {
    try {
        $cfgObj = [ordered]@{
            intervalMenit = [int]$script:intervalMenit
        }
        $cfgObj | ConvertTo-Json -Depth 2 | Out-File -FilePath $configFile -Encoding utf8 -ErrorAction Stop
        return $true
    } catch {
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Gagal menyimpan konfigurasi ke ${configFile}: $($_.Exception.Message)"
        return $false
    }
}

Muat-Konfigurasi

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

if ($global:kategoriHistory.Count -eq 0) { $global:kategoriHistory = @("NamaKlien", "internal", "Istirahat") }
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

function Get-AppIcon {
    $iconBase64 = @'
AAABAAMAEBAAAAEAIABoBAAANgAAACAgAAABACAAqBAAAJ4EAAAwMAAAAQAgAKglAABGFQAAKAAAABAAAAAgAAAAAQAgAAAAAAAA
BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAB5QStSikcy04VAMfh/OTD8ezUx/XcyM/10LjP9cy02/XIsOf1wKTv9byc8/HIoQPh1KkPW
bC43VwAAAACESi8wjkwy7olAKv+YZFX/qIF1/5loYP+fcmz/mmlo/5dmaP+ab3L/mnF2/5hsdP+HT17/byA7/3MpQvFwMTo0lFIz
j5VPMP+IRCr7jkw2/5BQPf+MT0H/gUY9/31DP/99QUH/ezk8/348Qv97O0f/dTBB/2wiOPt1JkH/di1FkplYM6iVUC3+f0En/H9C
J/+BPyj/fzwr/5FKQP+WUFT/hklZ/205S/9pMED/biQt/3AnNP9vJzj8dCc+/nUsRKudWzOnmVYt/8FXNPyfQy7/jkwu/7NmS/+a
Ukf/i0cy/5xIRf+yRnT/dmWd/2djmP9xLDv/cCg1/HUqPf94MEWqo2M1p5dVLP++bTH82m4z/49AKv+ARC3/gDcd/1JJgf9yTpP/
oUBM/3Q6TP9wicn/bXCf/3EkL/x3Ljz/eTNCqqZmNaehXyz/k1Yq/OCeO//GiT3/nlAu/2tkhf9DmP//PoX//1lIdP95Lif/dE1q
/2OFzP9uOEv8ei42/3s2QqqrajWnpmIr/5xfMfzGfzv/6Jg4/6R6Y/9tkbD/q3d5/32PwP9Env//Z05s/3wtKP9pYpj/a09y/H4u
LP98OkKqrnA1p6hlKf+vcjf8t4FE/+OcNv+wbi3/kUkd/957SP+fZl//bqDH/1i0/v9lQ1j/clt+/29Xe/yBMiv/fz9CqrJ1Naes
aSj/tn46/K93Pv/ElT//6bQ+/6pWKP/CfEv/l2td/41jY/96lrD/UaPm/1tciP93RE/8hTou/4RCP6q1eDWnsm8p/7J4NPzEl0z/
qHA6//DUU//nrjT/rnhG/6d4Wf+riXf/mFlM/3xtd/9Vmd7/ZFlw/IU9Mv+IRj2qt30zp7l3Kv+rayX81rBg/8OYU/+2hDf/xZg+
/6VsP/+nb0n/pHZf/5RYPv96YXb/fG2L/35dWvyGT0j/jEY2qbyBNai7eyv+r3Al/LuDOf/nzHr/wJlX/5pfMf+cZ0D/mGJB/41W
Pf+Feon/g4an/45ONP+OQSP8kEky/o1NO6vBhzaIxIAs/7FzJfqxcSb/t3wy/8ufVv/BnGb/sJFz/6aOfv+ejIf/mHx1/5VUL/+R
Tin/ikou+pZPNf+TUj2OwYs9IcCDMebDgCv/tHUn/7FxKP+raiT/rW8t/65zOP+pbjv/oWIu/5tVIP+WVSv/k1Is/5pVMP+XVjfp
lFw/JAAAAADGjj0yyo04wcGENPK8gDP4uXw1+bV4NPmxczP5rm8z+attN/mnazr5pGU5+KRkOfKnZD7DnmVDNQAAAACAAQAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAQAAKAAAACAAAABAAAAAAQAgAAAA
AAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFcLhcLWCwWF0YmEyh7QSx4ikUzxYpENOyJQzb5hkE2+4U+N/uDPDf7gTs5+345Ovt+
ODv7fDc7+3o1Pft6ND37eTM++3ozQft3MED7dS5B+3YvQvt1LUP7dCxD+3UsRPl2LEXtdy1FyXIuPX1TKRErUSgKGWoqKgwAAAAB
fz8ABEstDxFiNB8xi0kyu5BKNP+LRjL/hD8u/3w0Jv96NCn/eDAo/3o1L/93MzD/djEw/3MsLv91LTH/ciwx/3ErM/9wKTP/ayEu
/24lNP9tJTb/aB4y/2gfNf9pIDf/aR43/24iPf90KET/eSxI/3gvRMFhLiA3UCgNEz8AAARmMzMFVTMZHo5OM8qYTzT/hEIt/YE8
J/2NUT/+nnVn/55yZP+ddGf/kVtP/4xTSv+LU03/nHBp/4FFRP+MVVT/hUtM/4xYWf+Xa23/i15g/5Ztb/+UZmv/jl9m/4pWYP+d
dXr/cy5E/mkfOP1rIzv8eytH/3YuRdFcMRwkZjMzBQAAAACLTTOAnVQ3/4ZEK/qGQy3/h0Iu/4ZALf/Jsqb/qoBz/8y2q/+bbWP/
spCI/6N4c/++o5z/r46K/6N5eP+siYn/mWtt/8Kqp/+ccHT/rI2P/62Ljf+3m5z/lmpz/6J4gP+ITl//Zxgz/20jPP9rITr6fSxK
/3UuQ4kAAAAAZjMzCpNSNdiUTjD9iUQr/YlFLP+IRS7/hT8r/49QP/+LSTf/i0o6/5BVSP+bZVv/jE9H/4xNSP+TWlb/hEZE/5Ve
X/+JS07/gD5C/3o1Pf+KT1f/eDdC/3s6Rv98PEv/eDRF/3UvQv9tIjn/bSI7/2shOv1yJkD9dixH3moqKgyXVTYqllU0+Y1LLf+K
Ryv/i0cs/4lGLP+JRi7/hkAr/4dBLf+FPyv/gzwp/381Jv98NSn/cS4l/2knIP9oKCP/YyEe/2YkI/9sKCn/cywx/3IoMP9zKjT/
bygz/24lM/9uJTX/biU3/28nOv9uJDv/bCI6/20kO/92K0X8ei9KMKBeOT6aWDT/jUsr/4tJK/+MSSv/i0gr/4xIK/+LSC7/iUUv
/4lFMP+BQC3/cjUn/20xJv92OTD/gUE+/4dGSf+GRk7/fUBK/3E2Pv9mKS7/aCgr/3IuNv90MDv/ciw3/3EqN/9wKDj/byc5/28m
Ov9uJDr/bSM7/nktRv97NE5EoGI6QZxaNP+PTSv+i0kp/3Y/JP9vOyL/cTsi/4JDKP+MSS3/fT4o/3E2Jv+NSzr/rmJV/7trZv+4
bG//r2Zy/6ljev+WXHj/flFw/21HZP9qP1j/Yy07/2oqN/9zLz3/cSs3/3EpNv9wKDj/byc5/24mOv9uJDv+eS5G/30zTUWkYjpB
nlw0/5BQKf6PTyr/uFM1/65HM/+cRS//dzwk/3Y8JP+EQyv/tmVJ/8JxWf+tZFT/llBG/4M9Of+TWEb/g08+/3wzP/+dPl7/qkRx
/4Fhm/9udb7/ZUtx/2gsQf9yMED/cSs4/3EpN/9wKDf/bic4/24mOf56L0b/fTNJRaRmOkGgXjX/lFEq/otOKP/IZTf/7WU5/8xR
Ov+xUTX/dzwj/71oQf+3akn/lVM+/4I/MP+APS//ezQs/4FDL/+UTT//rz9W/81Idv/DS3z/bkRe/3h3uP9olvL/aGud/2sxTP9x
Lz//cSs3/3ApN/9vKDf/byc5/nsxRf99N0lFqGY6QaJhNf+VUyv+kE8p/5dXLf/qgDj/z2Ex/71LM/+dTCz/nFYz/4pHLv+UUDj/
llI8/4I/MP9zMiP/Wj1V/3A+Xv+bN0D/y1Bz/49Maf9xQlb/dTlN/298u/9ruP//cnSj/20uR/9yLjz/cSo3/3ApNv9wKDj+ezJE
/303SUWoaTpBpWQ2/5VWKv6XVSr/jU4p/8Z8Nv/yljP/v1st/59ALP9tNSD/fkAo/30/Kf98QS7/djId/1dZlf89cP//O2v9/2hU
l/+gPkf/eDc8/3o2P/93PE7/dURh/22Nzf9vuP7/bE9z/3AtPf9zLjn/cSs3/3AqNv58NEL/gTtJRaxtOkGmZjX/l1kp/pdYKf+W
VSr/m1wu/+mnOf/ppzb/x3I1/45QLP96Qyj/ekEw/3YxHP9iUWf/RYT//0N68f9AcfL/Qnb//2FKbv9tKiL/eztA/3o6Rv9zQFf/
cFh+/2Gd7v9jgL//bjBB/3QwOv9zLTf/cSw3/n42Qv+BO0lFrHE6QaloNf+aWin+mVop/5tdKv+GSyf/xXo5//G/R//svET/3ZVB
/8p6Q/+/WTn/k1BV/1CT7f9KpP//UaX+/0uX+v9Dffb/RHrt/18+UP9wLy3/ezk8/3VKYv9xSmj/amib/1yV8/9pQVr/dS82/3Qu
Nv9yLTb+fzdC/4E+SUWwcTpBq2o1/51cKf6dXSr/l1kn/59jNv+6cT3/4YQy/+WnR//bpU3/xYZW/5d6ef9aq+3/Vr///3yeyP+n
aXr/c5vb/0qk//9Ehvr/TYLe/2U9Tf9xMjP/ezpB/3o2Qv9zRlz/XIvr/2ZYhP92LDD/dTE3/3QuNP6AOUH/gT5GRbB1OkGtbTX/
n14p/qBfKv+WWCb/tHhA/7d5RP/EfDD/54Yp/9J2M/+lcUz/cXd7/4KEfv+FZVT/wF1D/9BgUf/Cbm7/Zqfe/1Cw/v9Klvz/XI/Z
/2s/UP9zNjj/ejtC/3cyOP9kecf/ZWql/3YtK/93Mzb/dTAz/oE7P/+FPkZFsHU6Qa9vNf+hYSn+omEp/5hbJ/+9g0b/u35E/6Js
Nv/tqjr/3ost/9F6LP+KSBv/gz8Z/6BUJ//KcEP/24Rm/7FlU/97R0T/crXh/17F//9Wqv//XYXI/2kyOf90Pkf/d0NM/2psqv9m
b7P/dzEs/3k1Nv93MjP+gj0//4VCRkWzdztAsHI1/6RkKP6kYyj/nF0n/8KLSf+/hkX/sIBK/9qnSP/ssTb/4pQ4/6xvMP9zQSb/
tmUy/8x3QP/ejVz/rouG/4FXXf+DT1P/gbfX/2XR//9Npv//VWuj/2hEV/90Z37/a2me/2xwsP95NS3/ejY0/3k0NP6FPz//hUZG
RbR5OkGydDX/pWcp/qVnKP+fYCb/wo9I/8SSS/+UVCX/r3c6/+/KRf/orT3/1Y8y/45NJv+yWiv/z3o5/8uMX/+YZVn/l3V0/4B+
mv+CXGz/h6nD/1zM//9Fqf//VWeb/2YhFP9rZZX/cGqc/3s1Kv97OTP/ejcx/oZCPf+IRkZFuH06QbV3Nf+naCj+p2gp/6JjJv+9
i0b/z6JU/5tiLf+hXy7/1rNU//LQR//rqTb/vHQv/6JDKf/KczL/soBa/5xpVf+OSin/kmlc/4lrbP+KSUX/hIea/2PE8/9Ft///
UG2k/1tNfv9vU27/fjos/347NP97OTH+iEQ8/4xJQkW7fztAt3k1/6lrKP6oain/p2cn/7N+PP/ds13/qHQ6/51cJ/+5iE7/9eJd
/+y9N//ipDT/y381/8B8Mf+nelb/rH1f/6N0Wv+wg2j/qI+K/5JjW/+RS0H/hF9l/2ykw/9Nu///SInY/2Y5QP93Lhv/fTw1/387
Mv6JRj3/jElCRbuDO0C5ezT/q20n/qprJv+rbCj/rHAx/9u1Yf/EmU3/pnM6/7J4P//bv1//+ulO/+6/N//3xz3/rHQw/6h5Vv+v
g13/pHJV/66CZ/+ulYz/mWtf/5BSP/+IV1r/e09W/2t3mf9dsOv/U5nZ/2lNXf97MyT/gD4y/oxJPf+MTUJFv4M7QLp9NP+tbyf+
rW4m/61vKP+tbin/x5lR/+rNcf+1hkT/pGUn/7eBQf/iyVX/7dhM/8qhQ/+VVCr/sYJZ/7CEXv+cY0L/tIhs/7GZjv+bbFv/lVpJ
/4lHM/94W2H/aobb/31WZP+BZ2D/aYau/3Neb/+CPy3+jUs9/5BNQkW8hTpBu380/69wJ/6wbyf/r3Ao/7ByK/+4fzb/5cp+/+zT
ef+xgD//pWYp/6xwNv+sdT3/n2Ey/55gMP+ocEb/p25I/5hZNP+dXjz/lmBL/5NeS/+OTTT/fFBG/2+Q2P93hbr/i0gw/40/Jf+M
QCb/hUw//4RDMf6OTDz/kFFCRcCJPkG+gjX/sXMn/rBxJ/+xcSj/sHQr/7R3Lf/Kmk7/9uad/+3Wfv+sfTv/p3U6/6t0Ov+maTP/
pmk1/6BrQ/+eaUb/n2A6/5pbOf+RZFP/hF5U/35USP95ltH/fJbR/4xTQ/+NSCz/i0oz/4pIM/+KQyz/h0Qv/pBOPP+QUUJFw4w7
PL+DNf+zdSf/sXQm/7F0J/+ycyf/snYt/7d7Lv/NoVX/79qL/+vSfP+5kVH/lWMy/5FZKv+RUR7/n3ti/519av+NSyH/iU8w/4RT
O/+Id33/i6TW/4eWwP+QXUv/kEsr/41ML/+MSS3/i0gv/4pHMf+IRjD+k087/5JWQ0TEijojv4U19rh4Kf+0cyb+s3Qm/7J0J/+y
cyj/s3Yt/7V5Lf/Aij//1K5j/+HDe//Ut37/t5Zr/6R+W/+eeWD/mnlm/5Z5af+Zi4v/nqK3/5ulwv+Wg4j/lVg6/5NPK/+RUS7/
j0wt/41KLv+MSS7/ikcv/4tIMv+SUTv7llZFLKqqVQPDiDfPw4Iv/bRzJfy1dCf/tHUn/7J1J/+zcyn/s3Ut/7F1Lf+xcyz/t4A9
/8OVWv/KqHf/ya+L/8Gsk/+6qZv/tKih/6uclf+hgXL/m2RC/5dTKP+VVSz/k1Mt/5NQLP+QTyz/jk0t/41KLf+LSC39lE81/ZZV
Ptd/VVUGAAAAAMOJOWbSkTj/tncn+bV1Jv+1dSf/s3Yn/7J0KP+ycin/sHMq/69zLP+tbyr/qWoo/6lqK/+qbTL/qnA6/6huOv+k
ZzP/n18q/5xaJP+aWSj/mFku/5ZWLf+UVCv/k1Ir/5JQLP+PTyv/jUwr/41KLvmjXT//llg/cAAAAAD/f38CqlVVA8WLOLXUkzj/
t3kp/bV2JvyzdSf+s3Un/rJzKP+wcCn/r3Ao/6xwKf+rbir/qWsq/6doKf+lZSf/pGMo/6JiKf+gYSv/nmAt/5xdK/+aWir/l1Yr
/5VULP+UUyv+klEr/pBPLP2RTy78qGE+/5xdP71/VSoGf39/Av//AAH//wABzH8zCsyPPKDLjjn/yIo1/7+BMP+7fS//uXsu/7d5
L/+2dy//tXYv/7N1L/+xczH/sHEx/69wMv+tbjL/qmwy/6hqMv+nZzP/pWUy/6JjMv+hYDP/n140/51dNP+fXjX/pWE7/6ZlQP+k
ZUOmnGI6DQAAAAH/AAABAAAAAP8AAAEAAAAAAAAAAMmRP0jMkz6oyI883cWLO+/CijvywYg78sCGPPK/hDzyvoM88ryCPvK7gD7y
uX8/8rh+QPK2fEDytHpB8rN4QfKydkHyrnNB861wQPKsbkHyq2xC76ttQt6ubkarqG1ITQAAAAAAAAAA/wAAAQAAAAAAAAAAAAAA
AAAAAACAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAAQAAAAAAAAAAsAAADSgAAAAwAAAAYAAAAAEAIAAAAAAAACQAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAVVUAA2YzGQpZMxkUZjMdI0MhDSZOKRc3eUAsc4dEM7OLRDXciUM08YhCNfiHQTb5hT83+YU9N/mEPTj5
gz05+YI7OvmAOjv5gDk8+X44PPl9ODz5ezY9+Xs2Pvl7NT75ejRA+XozQPl6M0D5eTJA+XcwQPl2MEH5di9B+XYuQvl2LUP5dS1D
+XQtQ/l2LET4dixF8nYtRd93L0O4bi06elYrGTtLKQYlXS4aJlwuFxZcLhcLPz8ABAAAAAAAAAAAVSoqBmktHhFnLxcgQSQOI3U9
LGiLSTTQj0k1/5BHNf+LRDT/iEM0/4Q/Mv+EPzT/gz41/4E7NP+BOzb/fzk2/346OP98Nzb/fDc5/3w2Of96NDj/eTQ5/3k0O/93
MTr/dzE7/3cwPP91Lzz/di49/3UtPf91Lj//cyw+/3IrPv9xKT//cSlA/3EpP/9zKkL/cyhC/3QoRP95LEj/ey5K/3kvSNhtLDVy
RycGJ14rHSNVJBgVPx8fCAAAAAAAAAAAXC4XC2A0Gh1FJhchhUgxkZRONv+RSjT/hkMv/oNBLf2BQC3+ezUm/oA5LP94Mib/djAm
/3w2Lf91Lif/dzMu/3MtKv92MjD/cSsr/3IqLP93MTT/cy0x/24nLf9wKzL/biYv/2wlLv9uJjL/ayMw/2kfL/9oHi//aB4w/2cf
Mv9qIjb/ZRwx/2geNf9gFC3/aBw2/20lPf5sJD39biY//ngrRv9+MEz/dC9Am1IwBiVfLx8gWyQSDgAAAAAAAAAAazUoEzMeChmH
SjCNnFM3/4xIL/2FQi39g0Et/4RBLf+CPiz/nG9f/31CM/+VZVj/lWlc/3tBNf+cbmP/hUY+/5BeVv98PTn/kWBa/5BdWP9yLTD/
fTs9/4xXVv98PUD/i1ZY/4tWWf96QEf/g05T/4dZW/+ZcnP/jFpi/4BLU/91OUb/kF9n/3g+S/+oh4j/f0RU/2kdNv9tJDz/bCM8
/2wjPP1xJ0D8gDBN/3MuQZlPKwAdXC4iFgAAAAB/f38CMxERD39FLliYUjf+jkow/IdELf6FQi3/hkEt/4dEMP9+NSH/uJOC/8e3
q/+8nY//r4l6/9fMvv+fb2H/gT0y/7iXi/+DQz3/tpaO/7aWjP+kgXv/k2Fe/66Hg/+ER0j/pX15/4tTVf/JuLL/xq+r/4JOVP+k
hoT/ro6N/7OTkv/Pwbn/gEhT/7GPkf+VZ2//spGU/2gdNv9tIzz/bCI7/2siO/9sIzv+cSdB/H0vTP9vLzplMzMAD38AfwJ/fwAC
QiEWF5JSNc2ZUjX/iUYt/IhELP+HRCz/h0Mu/4dDL/+EPSn/jU48/97Uzf+ZY1T/pntw/9fFvP+ccGf/kWNb/869uP+VZF//sY2I
/7yfmv+0lpP/nXFw/66NjP+acHH/xbGw/3QyOf/Mt7X/pn6B/49YYP/PwL//fEdQ/7GPlP/Ks7P/gk9b/7OTmf94Okr/uZqg/2wi
Ov9tIzz/bCI7/2whO/9sITv/bCM8/XgrR/93L0fZVS8cGwAAAAEAAAAAgkkyTJtWN/+PTC/9ikYt/4hFLP+IRSz/iEUt/4hELv+I
RDD/hD4r/6BrW/+IRDL/k1dH/4lJOf+YYVX/oHBm/6l7c/+WYFj/iUtF/5VbV/+kdHH/j1ZU/4lPTv+bamr/pXd4/4NFSP+LUFL/
gEBG/3QuN/+aaG//i1Jb/35BS/94NUL/jFNe/4BFU/91MUL/h0tb/24kOv9uJDv/biI7/2whO/9sITv/bCI7/28lP/19L0z/cjA/
VQAAAAAAAAAAlFQ2iKFZOP+NSy37ikcr/4pGK/+KRiz/iUYs/4hFLP+IRS3/iEUw/4I6Jf+HQi7/hD0p/4Q+K/+COCf/fTMl/3ov
Iv98Myf/fDQr/3gwKf90KyT/dS8q/3QuK/9wKCf/biQl/3QtL/9zKi7/dCwx/3YuNf9tIir/byUw/28nMv9wKDT/bCIw/20iMv9v
Jjf/ayAz/3AnOv9vJTr/biM7/24iO/9sIjr/bCI6/20kPPt/Lkv+dS5HkwAAAAAAAAAAmlc2sZ9ZNv+MSiz8ikkr/4pIK/+KRyv/
ikcr/4lGLP+JRiz/iEUt/4pGMP+IQy//iEMv/4dDLv+GQi//hUEx/4M/Mf+APDD/ezkv/3U1LP9xMiv/bC4p/2ktKf9pLSr/ai0r
/2wsLP9wLzH/czA0/3UvNP93MTf/di42/3QuOP9zLjj/ci04/3IrOP9xKTj/cSk6/28nOf9vJzn/byY6/24jO/9uIzr/bCI6/20k
O/x7LUj/eC9JvAAAAAAAAAAAm1o2xp1ZNP+NSyv8i0kr/4pJK/+LSSv/i0kr/4tIK/+LSCv/ikcs/4lGLf+JRS//iEQv/4dDLv+E
Qi3/gD8t/3o5Kv9uMCX/Ziwh/2YsI/9qMCn/cDUx/3M3Nv9yNjf/bTM0/2YtLv9gJyb/XyMk/2QnKf9tLDH/ci42/3QuN/9zLjj/
ciw3/3ErN/9xKTf/cSg3/3AnOP9wJzn/byc5/28lOv9uJDv/bSM6/2wkO/15LEb/ejFKzgAAAAAAAAAAnVw3zZ5ZNP+OTSv9jUor
/4tJKv+IRyn/hUYo/4VFKP+FRSn/h0cp/4lHK/+KRi3/iUYu/4ZDLf99PSr/bTIj/2gvI/95PDD/kk1D/6VaVf+tYGH/sGJq/7Fl
cv+vZXj/qGF7/59cev+RVnP/fkZc/2cwPv9dJCr/YiYs/20uOf9xLzv/cy45/3IrN/9xKjb/cSk2/3AoN/9wJzn/byc5/28nOf9u
JTr/biM7/20kO/15LEX/ezBJ0QAAAAAAAAAAn102zZ9bM/+PTiv9j0wq/4lJKf90PyL/azkg/2k2IP9rNiH/eD0l/4RFKf+JRyz/
iEYr/3o7J/9rMSL/gkMx/6lfTP+7a1z/wGxj/75tav+2bG7/sGtx/6dicP+jX3T/oWJ6/4tTcP94TGr/c0xu/3BNcv91T3L/az9Y
/10nNv9mKzz/cDFB/3IuPP9yLDf/cSo2/3EoN/9wKDf/byc4/28nOf9vJzn/biU6/20lO/16LUb/ezJJ0QAAAAAAAAAAoWA4zKBc
NP+RUCr9j08p/45NKv+sUDT/oEUw/55GMP+SRCz/bjYh/3I5I/+DRSn/djsk/3c7Jv+nXUP/wmxS/8JvWf+8cV//rGZZ/5pVTP+O
SUL/gz06/5JWQv+LUT//Yyss/3U3Pv+PPlj/jzxd/5lGb/+DWo7/c220/25ppv9iPlr/ZCtC/28zR/9xLz//cSw5/3EqN/9xKTf/
cCg3/28oOP9vJzn/biY5/20mOv17LkX/fDJJ0QAAAAAAAAAAomE4zKFdNP+SUCr9klEo/4tOKf/WZz3/7F87/9BQOv/NUDz/w1g7
/3w+Jv9pMx//gEIp/7hmQv/Fbkz/wHJW/6VgS/+NSjn/gT0v/344Lf+AOC//dS4p/6NuTv+ZbUz/fS4z/7pGYP+7P2f/z0R5/9ZL
hf95SWr/dXe9/3KF3v9wiNb/ZFiD/2MvTP9vNEr/cTBA/3EsOP9xKzb/cSk3/3AoNv9vJzj/byc4/24nOf17L0X/fDNJ0QAAAAAA
AAAAo2I5zKJfNf+UUSr9lFEp/4xNKP+eWTD/7XE7/+VmNf/ATjX/xlA5/75aOf9tNR//qVk1/8FqQv+3bEn/k1I6/41LOP+DPzD/
hkIy/4RBM/+BPDL/djUt/3tCPP+ESUb/sEhV/6s+V/+7Rmv/3FKK/6VIa/9hOU3/ekxn/3h/vf9kiuv/aJ7y/21yov9mNFb/bzRK
/3EvP/9xKzj/cSo3/3EpNv9wKDb/byg4/28nOf18MUT/fDRH0QAAAAAAAAAApWU5zKRhNf+VUyv9lFEq/5RRKv+KTSj/0HQ8//J6
Nf/WZjT/tkcx/8lWNv+YSCz/k0sq/7BkPv+MSjH/gD4o/6ZhR/+eWkL/gj8v/4NAMv93Niz/bCka/14tJv93MTL/jy0w/6U/Uf/H
T3D/yU54/35NbP93WHv/dTJB/3E/W/90gr3/Y575/3K3/v9ydqX/aDNV/3EzR/9yLTz/cSo3/3AqN/9wKTb/cCg3/28oOf18MUT/
fTVH0QAAAAAAAAAApmY5zKZjNf+WVSv9lFIq/5VTK/+OTij/pWMy/+6KOP/phDH/wlsw/7NCLP+4UzL/fUEm/4RDKf+KRy3/ikcv
/4lHMP+PTjb/hUIw/3w6Lv9sLyL/VlSN/0hq3P9NaNv/YkyF/5E1Pf+9TWn/qEph/3A4Qf97OUb/eDpJ/3U/Vv9zRWb/dY7I/2Gq
//98wPn/cF6L/2wyTP9xMUL/ciw5/3ErOP9wKzf/cCk2/3ApN/18MkL/fTZH0QAAAAAAAAAAp2k5zKdlNv+WVyr9lVUp/5VUK/+W
VSv/jE8p/9aMPP/ymTH/5I0y/7NWLf+sQCz/gzsl/3A5If+BQyn/gEIq/39AK/98Pir/ej0v/24sGP9bYZn/Pnr//zlo9/86Zvn/
QHP//2dVk/+cOkT/gDxD/3QyMf97Nz//eTlG/3g/Uf90RWD/ck93/3Ca2/9lsv//c5/X/2c6Xf9wNEf/ci87/3MtOP9yLDj/cSo2
/3AqN/19M0H/fjhG0QAAAAAAAAAAqGo5zKhmNf+YWSr9l1gp/5dXKf+ZWCv/kFAp/6lpM//xrDz/6qMv/+WYN//Gcjj/mU4v/2Y0
H/9mMh7/ZjIf/2cxH/9nNCX/ZSgT/2RRYv9Ih///QHLw/0F18f8+bvH/PWfx/0d5/P9uTW7/ZCUg/3Q3Of96ODr/ejlC/3k7Sf93
QlX/cD5Y/3Ngh/9kn/D/XaX8/2hlj/9sMEb/czNA/3MuOP9zLTf/ciw3/3EsNv1+NUH/gDlG0QAAAAAAAAAAqms5zKpoNP+aWSn9
mFko/5hZKf+ZWir/mlos/4NHJf/Nhjj/8b9D/+q1Of/lnjn/3JA9/8SAQP+xbz7/rGM//6ZZR/+aRj3/f0VF/1CM5/9FiPn/TJD0
/0uR9v9MjPf/Q3jz/z5y+P9Lfef/XjZC/2ksK/92ODn/ejk9/3o6RP92PEz/a2KQ/21Tev9qdKf/V5v//2WKzP9oNk3/cjRC/3Qv
N/90LTb/cy03/3EtN/1+NkH/gDpG0QAAAAAAAAAArG45zKxpNP+cWyn9mlop/5lbKf+aXCr/l1kp/4JLKP+yZTb/55hB/+3IUP/t
xUX/4aM+/9iKPv/Ne0L/wm9K/7lbRf+dRTn/Z4vL/0ib/f9RovX/Uq3//1Kn//9Mmvv/UJX3/0J78v8+e/7/UXrN/18uOP9rMTP/
djg5/3s3PP94QVD/c1V3/3Q/Vv9yTmn/YY/m/1uR8f9lTGz/cS88/3UyOv90LzX/cy01/3MtNv1/NkH/gTtF0QAAAAAAAAAArW45
zK1rNP+dXCn9nFwp/5tcKf+dXir/kFMm/6RnOf+ybkH/1Hkv/+SDM//puVT/6MBS/9+oTf/TjEr/xW1A/59aR/9mjsH/Ra7//1e8
//9cv///hZG5/6Jsgf9qpez/SKD9/1Gb9/9CffH/QIj//1p6uf9gLTz/bTQ3/3c5Ov97OD7/ejU9/3g9Tv92Okn/Z3Sx/1iQ/f9k
Zpb/cC02/3c0O/91MDX/dC81/3QuNf2AN0D/gTtF0QAAAAAAAAAAr3A4zK5tNP+fXin9nlwp/51cKf+eXir/j1Qm/7h8Rv+8dEP/
sXQ3/+uKLf/geir/0oE5/9SOSv+0iGb/h4uQ/2ux4P9fw/3/cb/k/2+duP+ne3v/vlNI/8RUUP+5cH7/arDz/0yp/v9Uo/b/Q4Ly
/0iW//9lfK//Yi9E/282Of93Ojz/ejtD/3k7R/93ND//bFh9/1yM9P9kd7j/cDA4/3c0Ov91MTT/dTAz/3UvNP2BOT7/gT1E0QAA
AAAAAAAAr3E5zLBuNP+gXyn9n14p/59eKv+eXin/k1kq/8CESv/Lh0n/mF80/9iTOv/ukyz/2n4s/81rK//BcTj/c1M//4VgSP+S
ZET/hFAy/4pEI//IXz7/wWNO/89yZ//UaWP/nnF3/2Gy7v9Qs/7/W673/0WL9P9Upv//b3+t/2UyR/9wODn/dzo9/3o8Rf94N0H/
ckhc/2KF4f9jfc3/bjg//3gzNf94MzX/djIz/3UxM/2COj3/gj9D0QAAAAAAAAAAsHM5zLJvNf+iYCn9oGAp/6FgKv+eXij/mGAt
/8eLTP/Nj07/kVQr/6VnLP/tpDT/55ow/9R/Lv/fgy7/pWIo/3c8Hv+SUCj/eUIj/6pkOf/IbEH/zHRQ/9p9Zf/KeWf/gT0x/4Rl
b/9tv/H/VL3//2e8+P9Ll/b/Wq3//2dok/9lLjr/czk6/3c1Nf94LjD/cztG/2Z9z/9jftX/bz5I/3gzMf94NDb/dzIz/3YyNP2D
PD3/g0BD0QAAAAAAAAAAsXQ5zLNxNP+kYyn9omEo/6JhKf+fXif/nWQw/8yTT//Ii0r/pG44/7iQVf/lr0//7Kcu/+GcOf/XgjH/
0Yg2/3tIJ/+BSSj/hEwp/8JtNv/Dajj/1oVW/96CW/+9iXn/eEhD/343K/+Ja3n/fMnx/1vK//9uxfj/TJv5/1Og9P9hU3L/Ziwx
/21Wdf9zeaH/c1Zk/2hyuv9ngNf/cUNO/3k0L/95NjX/eDQ0/3g0NP2FPT7/hEFD0QAAAAAAAAAAsnU4zLRzNP+kZSn9o2Mo/6Nj
KP+hYCf/oGcx/86aUf/JkUr/p3I6/72LTv/Dk0v/8Lk3/+y1O//bkjb/45My/6NpLv9oNh//nFkr/71lMP/Gczz/14NN/9uNW/+9
nZH/mX2M/4JfZf95NzH/i2Jw/4vM7P9i1P//YL33/0qc+/9Nl+z/XEVc/2pGW/90b4z/cVBZ/2pys/9rf9D/dEVN/3o1Lv96NzT/
eTUz/3k1NP2GPz3/hkND0QAAAAAAAAAAtHY5zLV1Nf+mZyn9pGYo/6RlKP+kYyf/oWcv/86cUf/RnVD/m2Mx/5lWJP+eYDD/4rlN
//HDN//mskb/4ZIw/9GQNf9yPSD/qlcp/7NbLP/Jdjr/2YVD/8ySav+VZGH/l2RT/52Xr/+AjbP/c01Z/4dZZ/+Ovdr/Zdf//1S5
+P9Gmvv/Tpfq/15BTf9lHhX/aTk8/2t0s/9teL3/dUFD/3w3L/97OTP/ejcx/3o3Mv2HQDz/h0RD0QAAAAAAAAAAtXk4zLd2NP+n
Zyn9pWco/6VnKP+nZyj/oWUs/8qcUv/Xp1X/oW44/51gLP+fXSv/vpJO//PTR//syEb/4p86/+iiM/+raS7/nUMl/7NcLP/KcjX/
0oVA/7CAYv+gcWb/ikcn/5BPNP+VfID/g57F/4FeZv+NUlf/jJ63/2XS//9Rwf3/R6D7/0qV7P9cRFH/YzM1/2htrf9tbqX/eDw2
/347Mv99OjP/ezkx/3o5Mf2IQzv/iEVB0QAAAAAAAAAAtno5zLl4NP+oaSn9p2go/6ZnKP+oair/omQo/8WYU//crlj/r39A/5Za
KP+oaC7/pGg3/+bLZ//010T/6rtD/+ijMf/YmTf/kz0m/7NTLP/HajP/vXs5/6Z5YP+tgGv/ikwu/5BVPP+LRin/jFRB/4tcUv+F
TUX/hUdI/4l3hv9zxen/U8z//0Sm/v9Mluz/VFV7/1ZMg/9qXIT/eTgs/388NP9/OzP/fToy/3w5Mv2JRDv/i0dA0QAAAAAAAAAA
t3s5zLp6NP+qayn9qGoo/6dpKP+payr/pWYn/7uLSv/esln/x5tQ/5VcK/+pazH/nlkk/8WcX//55V7/79BD/+etNP/ssDX/yYk4
/7FWLv/Shzv/oGct/66EZv+whmj/nGZI/7eSev+pfWT/xaye/6GZov+SYFf/mGJZ/4tMR/+IUFP/eZOn/2HN/P9It///RJj5/1Bp
q/9lOUP/cDIl/3g6Mv9+OzL/fzsy/346M/2KRTz/i0lA0QAAAAAAAAAAuX05zLt8NP+qbCj9qWsn/6lrKP+qayn/qmwq/7B5Ov/a
s17/3bRe/6BtOP+aXyr/tIFD/653Q//q1W//9OBJ/+3IQP/prDH/7bI3/+uxOf/YqD//iksm/7eQaf+4kG7/lFk6/6h7YP+ib1P/
sYp2/5+Df/+WaV//l11O/41QRP+HUk//e1ht/3lia/9lpsf/UsD//0qv//9Za5r/bCod/3IxJf93OjL/fjsx/4A8Mv2MRzz/i0pB
0QAAAAAAAAAAun85zLx9M/+sbSj9q2wm/6tsJ/+rbCj/rXAt/6xuLf/PqWH/5cBg/8CWTv+fazT/xZdQ/6dmLP/GoFv/+/Bk//Da
Rf/txz7/6LIz//PCPP+zfzr/jUkm/7uTav+3j2n/m2JB/7iPc/+mdVn/u5iA/66Ykf+bcWX/llpH/45RQ/+NUEX/g26D/3RJTv9s
UW//bIvF/2St3f9Nuf//VY3P/3JAQ/97MB3/fjsw/4E+Mv2NSDz/jEtA0QAAAAAAAAAAu4A4zL19M/+ubij9rW4m/6xtJv+tbib/
rnAq/69xLP+/jUn/48Vr/+XEZv+xgkb/n2In/7BzMv+sbzX/3cRk//nsVv/46U7/+eZO/9CpRf+aXTP/l1Uq/7iPZv+3j2f/mF07
/6FvUP+qe1//waSQ/6men/+YcWX/m2BK/5FVQ/+MUUT/hEEs/3dWV/9sjtv/a3TA/31LTP+EZVr/bZq7/1ic2/9sY37/gUAz/4JB
MP2OSzz/jkxB0QAAAAAAAAAAu4I4zL5/Mv+ubyf9r28m/69vJ/+ubyf/rnAp/7J2MP+1eTD/2Ldx/+7Sdf/ixHD/p3M1/6pvL/+w
dDP/q2wy/76QRP/IoEf/uYlB/55gM/+gZDX/l1Yq/7mPaP+8lHD/lFMt/6JqR/+ncVH/sH9l/6N2Yv+bZlH/m2FL/5FWRf+HTDv/
d0c5/3OJwv9rker/eHif/4hELP+MQSr/jD0i/4VRQv92bYH/fk5M/4U/LP2PTDz/jkxA0QAAAAAAAAAAvoM5zMCBM/+wcSf9sG8n
/7BwKP+vcCj/r3Ep/7F0Lf+2ejH/xZJI/+zXk//02nn/38Rz/6ZyNf+nbi//r3Mz/6RmMP+kajn/oWAw/6RnM/+iZjT/nV8x/6lw
Rv+pcEn/mFky/5laNf+WVzX/lFEx/45aSP+NVD7/kFQ//4lOOv98RTL/dYKr/26V6v92jsz/iVFB/4xGL/+LSTX/ikg0/4pCK/+M
PSL/h0It/4VDMf2QTDv/jk8/0QAAAAAAAAAAv4U6zMGDNP+xcyf9r3In/7FxKP+xcSj/sHIp/7B0K/+0eTL/u4Ex/9ewZv/16Kb/
9+GD/9/Ecv+lczX/mV0k/8CWUv+7jUv/pGYw/6ZqNf+jZjT/omU1/5pgOP+XXTj/n2A4/5xeOv+aXj7/mlk5/5R0cP+Jfov/hUMl
/3pKOf98iK3/d5vm/3iY2v+IYl//jkcr/41LM/+LSC//i0cx/4pHMv+IRzP/iEUw/4dEMP2STTv/j09A0QAAAAAAAAAAwYY5y8OE
NP+ydCf9sXQl/7B0KP+xcij/sXIn/7B0Kf+ydi3/t3wz/8GINf/evnX/9uim//Tcev/hxnL/q4BF/5loMv+VXSj/oGYw/6RpNP+k
aTf/oGAs/6mJcP+njHv/nFsv/5xhP/+YXT7/klk8/4lOMP+AVkf/gWBY/4OTuv98nd7/gKDZ/4xtbv+PSSz/jk0z/41KLv+MSi7/
i0gv/4tIMf+KRzH/iEUv/4dFMP2TTjr/klE/0QAAAAAAAAAAwYg5wsWHNv+1dSj8s3Mm/7J1Jv+xdCf/snMn/7JyJ/+ydSr/tHcu
/7h9M//BiDb/2LJl/+7clP/u1Hv/48Rx/72YWP+abT3/i1Yp/4pSJP+PVyr/kVAg/6SNf/+jk4//jk4j/4tRL/+ESSn/gkou/4Ja
Sf+KfYT/k6HI/4uj1/+KnMX/j2tk/5JOL/+QUTT/j0wt/41LLf+NSi3/jEku/4tIL/+KRzD/iUYw/4hGMf2VUDv/k1JAzgAAAAAA
AAAAwok5qcuMOP+1dyn7tXMm/7RzJv+ydCb/snUn/7J0KP+ycyj/snQs/7R3Lv+3fDP/vIIz/8iWSP/bvHP/48d6/+LCeP/YuXv/
wJ9t/6eBWP+Ybkr/kF89/5FmTf+QaFH/i11A/41nUf+Sdmv/m4+U/56it/+Ypsf/laLD/5aNm/+VX0n/lFAv/5JTM/+QUCz/j04s
/45LLf+NSi7/jEku/4tJL/+KRy//ikcx/4pHMvyZUz7/lVVAtwAAAAAAAAAAw4g7edCRO/+3eSv7tXQm/7V0J/+0cyb/tHQn/7J2
KP+ydCf/snMo/7N0LP+zdi7/tXky/7d7Mf+4ezH/wpFN/9Gucf/XuX7/1LmE/9C2iv/Kso7/wauP/7mijP+0oZL/sqeh/6+qrf+r
rLX/pqi5/6Kis/+gk5f/mnBb/5ZUL/+VVTD/lFUw/5NRLf+SUSz/kE8s/49NLP+OTC7/jUot/4xJLv+LSS//ikgv/4xKMvufWEH+
llZBiAAAAAAAAAAAvoc8M8iNOf68gC/9tnYo/7R0Jv+1dSf/tXQn/7R1J/+ydif/snQo/7NyKf+ycyv/sXUt/7F2Lv+ydjD/sXIr
/7ByLf+2f0H/v5Jc/8Wgcv/Gp4D/w6qM/8CslP+8qZj/tqWZ/7GglP+slof/pYJs/55qR/+aWCz/mFYq/5dZMP+VVi3/k1Qr/5NS
LP+TUSz/klAs/5BPK/+OTiz/jkst/41KLf+MSi3/i0ov/5BNNP2eWUH/j1c/QAAAAAD/f38CAAAAAsSKOLzNjTb/t3or+7V3J/+2
dib/tnYm/7V1J/+zdSf/snYn/7JzKP+ycin/sHIq/69zKv+vciv/r3It/69yL/+sbSz/qWko/6lpKv+qbTH/q3E5/6t0QP+qckD/
p2w6/6NlMv+gXyv/nFsm/5tbKf+aXS7/mFst/5dXLP+WViz/lVQs/5RUK/+TUiv/klEs/5FQLP+QTyv/jk4s/41LLP+NSy3/jUwx
/J1ZPf+YWD/Kfz8/BH9/AAL/f38CAAAAAMGEODLKjjn6w4Yy/Lh6Kv22dyf/tnYm/7V2J/+0dSf/s3Yn/7J1J/+zcyn/sXIp/7Bx
Kf+vcSn/rXEp/6xvKv+sbyz/q24t/6ptLP+oayv/pmgp/6VlKf+kZCn/o2Mq/6JjLP+gYi7/n2Et/51fLP+cXSv/m1sr/5lZK/+X
Viz/lVUs/5VUK/+UUyv/k1Ir/5NRLP+QUCv/j08r/49NLf+QTjD+l1Y3+6BfQf+YWkE+AAAAAKpVVQMAAAAAf38/BAAAAADDijhn
1JU9/8KFM/65fCz8t3kp/7Z3KP+1dij/tHUn/7R1J/+zdCj/snIq/7FxKf+wcSn/r3Ep/61vKf+rbin/qmwq/6lrKv+oayv/p2kr
/6doK/+mZiz/pGUs/6NjK/+iYiv/n2As/59fLP+dXiv/nVwr/5taK/+ZWCv/l1Ys/5ZVLP+VVCz/k1Mr/5NRLf+TUS7/klEv/5NS
MfyaWDj9qmVE/5leQXQAAAAAfz8/BAAAAAAAAAAAAAAAAL9/PwQAAAAAxY08as6RO/zQkDn/voMy/7t+Lvy5eiz9t3ks/rZ4K/61
dyv+tHUs/rNzLP6ycyz+sXIs/rBxLP6ucSv+rm8t/q1uLf6rbS3+qmwu/qprLf6oaS7+p2gu/qZnLv6kZS3+o2Qu/qJiL/6gYC7+
n18u/p1eLv6cXC/+m1ow/ppZMP6ZWDD+l1gw/phXMf2YWDT8mlo3/6hkP/+oZkT/n2FCcwAAAABmMzMFAAAAAQAAAAAAAAAAAAAA
AAAAAAB/fz8EAAAAAMGIODbPkz22yo88/M+SPP/JjDj/xIg3/8KGNv/AhDX/v4M1/76CNv++gDb/vH82/7t+N/+7fjb/un03/7h8
OP+3ejj/t3o4/7V4Of+0dzr/s3Y5/7F1Ov+vczr/rnI6/65wO/+tbjv/q207/6psO/+oajv/qGg8/6dnPP+mZzz/pmc8/6ppPv+t
a0L/qWhC/qpqRb6jZEI9AAAAAH8/PwQAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAf38/BAAAAAAAAAAAypE9Os2RPorKkD3C
yJA938eOPenFjT3rxYs968SKPOvEij3rwog+7MKHPuvBhz7rwIZA676FQOu9hEHrvINB67yCQ+u6gUHsuoBD67d+Quy2fUTstnxE
67V7ROu1eUTrs3dE7LF1QuywdUPrr3ND665wQ+uub0PprXBE361vRMOvcEaNr29LQAAAAAAAAAAAfz8/BAAAAAAAAAAAAAAAAAAA
AACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACA
AAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAA
AAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEA
AIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAACAAAAAAAEAAIAA
AAAAAQAAgAAAAAABAACAAAAAAAEAAIAAAAAAAQAAgAAAAAABAAAAAAAAAAAAAEAAAAAAAgAAoAAAAAAFAADQAAAAAAkAAOgAAAAA
EwAA9gAAAABvAAA=
'@
    try {
        $bytes = [Convert]::FromBase64String(($iconBase64 -replace '\s+', ''))
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        try {
            return New-Object System.Drawing.Icon($ms)
        } finally {
            $ms.Dispose()
        }
    } catch {
        return $null
    }
}

$script:customAppIcon = Get-AppIcon
$script:appIcon = if ($null -ne $script:customAppIcon) { $script:customAppIcon } else { [System.Drawing.SystemIcons]::Application }

function Tampilkan-Popup {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Pencatat Timesheet"
    $form.Size = New-Object System.Drawing.Size(600,320)
    $form.StartPosition = 'CenterScreen'
    $form.TopMost = $true
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    if ($null -ne $script:appIcon) { $form.Icon = $script:appIcon }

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
    if ($null -ne $script:appIcon) { $form.Icon = $script:appIcon }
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
    $bottomPanel.Height = 50
    $bottomPanel.Padding = New-Object System.Windows.Forms.Padding(10, 10, 10, 10)

    $buttonFlow = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttonFlow.Dock = 'Right'
    $buttonFlow.FlowDirection = 'LeftToRight'
    $buttonFlow.WrapContents = $false
    $buttonFlow.AutoSize = $true
    $buttonFlow.AutoSizeMode = 'GrowAndShrink'

    $btnRefresh = New-Object System.Windows.Forms.Button
    $btnRefresh.Text = "Refresh"
    $btnRefresh.Size = New-Object System.Drawing.Size(85, 30)
    $btnRefresh.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $btnRefresh.Add_Click({
        $script:rekapRows = @(Buat-DataRekap)
        Isi-GridRekap
    })

    $btnBukaCsv = New-Object System.Windows.Forms.Button
    $btnBukaCsv.Text = "Buka Rekap CSV"
    $btnBukaCsv.Size = New-Object System.Drawing.Size(130, 30)
    $btnBukaCsv.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $btnBukaCsv.Add_Click({
        if (Test-Path $rekapFile) {
            Start-Process -FilePath $rekapFile
        }
    })

    $btnTutup = New-Object System.Windows.Forms.Button
    $btnTutup.Text = "Tutup"
    $btnTutup.Size = New-Object System.Drawing.Size(85, 30)
    $btnTutup.Margin = New-Object System.Windows.Forms.Padding(0)
    $btnTutup.Add_Click({ $script:rekapForm.Close() })

    $buttonFlow.Controls.Add($btnRefresh)
    $buttonFlow.Controls.Add($btnBukaCsv)
    $buttonFlow.Controls.Add($btnTutup)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Dock = 'Fill'
    $lblStatus.TextAlign = 'MiddleLeft'
    $lblStatus.AutoEllipsis = $true

    $bottomPanel.Controls.Add($lblStatus)
    $bottomPanel.Controls.Add($buttonFlow)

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

function Tampilkan-DialogIntervalKustom {
    if ($script:dialogIntervalTerbuka) {
        if ($null -ne $script:dialogIntervalForm -and -not $script:dialogIntervalForm.IsDisposed) {
            $script:dialogIntervalForm.Activate()
        }
        return $null
    }

    $script:dialogIntervalTerbuka = $true
    $form = New-Object System.Windows.Forms.Form
    $uiFont = New-Object System.Drawing.Font("Segoe UI", 10)
    $hintFont = New-Object System.Drawing.Font("Segoe UI", 8.5)
    try {
        $form.Text = "Ubah Interval Popup"
        $form.ClientSize = New-Object System.Drawing.Size(360, 155)
        $form.StartPosition = 'CenterScreen'
        $form.TopMost = $true
        $form.FormBorderStyle = 'FixedDialog'
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Font
        $form.Font = $uiFont
        if ($null -ne $script:appIcon) { $form.Icon = $script:appIcon }

        $lblJudul = New-Object System.Windows.Forms.Label
        $lblJudul.Text = "Masukkan interval popup ($($script:minIntervalMenit) - $($script:maxIntervalMenit) menit):"
        $lblJudul.Location = New-Object System.Drawing.Point(16, 16)
        $lblJudul.Size = New-Object System.Drawing.Size(328, 22)
        $form.Controls.Add($lblJudul)

        $numInterval = New-Object System.Windows.Forms.NumericUpDown
        $numInterval.Location = New-Object System.Drawing.Point(16, 46)
        $numInterval.Size = New-Object System.Drawing.Size(140, 28)
        $numInterval.Minimum = $script:minIntervalMenit
        $numInterval.Maximum = $script:maxIntervalMenit
        $numInterval.DecimalPlaces = 0
        $numInterval.Increment = 1
        $numInterval.ThousandsSeparator = $false
        $nilaiAwal = [Math]::Min($script:maxIntervalMenit, [Math]::Max($script:minIntervalMenit, [int]$script:intervalMenit))
        $numInterval.Value = $nilaiAwal
        $form.Controls.Add($numInterval)

        $lblSatuan = New-Object System.Windows.Forms.Label
        $lblSatuan.Text = "menit"
        $lblSatuan.AutoSize = $true
        $lblSatuan.Location = New-Object System.Drawing.Point(164, 49)
        $form.Controls.Add($lblSatuan)

        $lblInfo = New-Object System.Windows.Forms.Label
        $lblInfo.Text = "Pengaturan disimpan otomatis ke config.json"
        $lblInfo.ForeColor = [System.Drawing.Color]::DimGray
        $lblInfo.Font = $hintFont
        $lblInfo.Location = New-Object System.Drawing.Point(16, 80)
        $lblInfo.Size = New-Object System.Drawing.Size(328, 20)
        $form.Controls.Add($lblInfo)

        $btnSimpan = New-Object System.Windows.Forms.Button
        $btnSimpan.Text = "Simpan"
        $btnSimpan.Location = New-Object System.Drawing.Point(166, 110)
        $btnSimpan.Size = New-Object System.Drawing.Size(85, 30)
        $btnSimpan.Add_Click({
            $rawText = $numInterval.Text.Trim()
            $parsed = 0
            $valid = [int]::TryParse(
                $rawText,
                [System.Globalization.NumberStyles]::Integer,
                [System.Globalization.CultureInfo]::InvariantCulture,
                [ref]$parsed
            )
            if (-not $valid -or $parsed -lt $script:minIntervalMenit -or $parsed -gt $script:maxIntervalMenit) {
                [System.Windows.Forms.MessageBox]::Show(
                    "Masukkan angka bulat antara $($script:minIntervalMenit) sampai $($script:maxIntervalMenit) menit.",
                    "Interval Tidak Valid",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Warning
                ) | Out-Null
                [void]$numInterval.Focus()
                $numInterval.Select(0, $numInterval.Text.Length)
                return
            }
            $form.Tag = $parsed
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        })
        $form.Controls.Add($btnSimpan)

        $btnBatal = New-Object System.Windows.Forms.Button
        $btnBatal.Text = "Batal"
        $btnBatal.Location = New-Object System.Drawing.Point(259, 110)
        $btnBatal.Size = New-Object System.Drawing.Size(85, 30)
        $btnBatal.CausesValidation = $false
        $btnBatal.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $form.Controls.Add($btnBatal)

        $form.AcceptButton = $btnSimpan
        $form.CancelButton = $btnBatal
        $form.Add_Shown({
            $form.Activate()
            [void]$numInterval.Focus()
            $numInterval.Select(0, $numInterval.Text.Length)
        })

        $script:dialogIntervalForm = $form
        $dialogResult = $form.ShowDialog()
        if ($dialogResult -eq [System.Windows.Forms.DialogResult]::OK -and $null -ne $form.Tag) {
            return [int]$form.Tag
        }
        return $null
    } finally {
        $script:dialogIntervalForm = $null
        $script:dialogIntervalTerbuka = $false
        $form.Dispose()
        $uiFont.Dispose()
        $hintFont.Dispose()
    }
}

$statusKonfig = if ($script:configDimuat) { "dimuat" } else { "default" }
Write-Host "======================================================"
Write-Host " Aplikasi Pencatat Timesheet (v2.1) berjalan..."
Write-Host " Author : trims@duck.com"
Write-Host " GitHub : https://github.com/buayaonline/Aktifitasku"
Write-Host " Popup akan muncul setiap $($script:intervalMenit) menit ($statusKonfig)."
Write-Host " Log disimpan di: $logFile (Append mode)"
Write-Host " Konfigurasi di : $configFile"
Write-Host " Ikon aktif di System Tray (klik kanan untuk menu)."
Write-Host "======================================================"

$appContext = New-Object System.Windows.Forms.ApplicationContext

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = $script:intervalMenit * 60 * 1000

$notifyIcon = New-Object System.Windows.Forms.NotifyIcon
$notifyIcon.Icon = $script:appIcon

function Perbarui-TrayTooltip {
    if ($null -eq $notifyIcon) { return }
    $teks = if ($script:timerDijeda) {
        "Aktifitasku v2.1 (Dijeda - $($script:intervalMenit) menit)"
    } else {
        "Aktifitasku v2.1 - Interval $($script:intervalMenit) menit"
    }
    if ($teks.Length -gt 63) {
        $teks = $teks.Substring(0, 63)
    }
    $notifyIcon.Text = $teks
}

function Perbarui-MenuInterval {
    if ($null -eq $script:menuInterval) { return }
    $script:menuInterval.Text = "Ubah Interval ($($script:intervalMenit) menit)"

    $cocokPreset = $false
    foreach ($item in $script:menuIntervalPresetItems) {
        $isAktif = ([int]$item.Tag -eq $script:intervalMenit)
        $item.Checked = $isAktif
        if ($isAktif) { $cocokPreset = $true }
    }

    if ($null -ne $script:menuIntervalKustom) {
        if ($cocokPreset) {
            $script:menuIntervalKustom.Text = "Kustom..."
            $script:menuIntervalKustom.Checked = $false
        } else {
            $script:menuIntervalKustom.Text = "Kustom ($($script:intervalMenit) menit)..."
            $script:menuIntervalKustom.Checked = $true
        }
    }
}

function Terapkan-Interval {
    param([int]$MenitBaru)

    if ($MenitBaru -lt $script:minIntervalMenit -or $MenitBaru -gt $script:maxIntervalMenit) {
        return
    }
    if ($MenitBaru -eq $script:intervalMenit) {
        return
    }

    $script:intervalMenit = $MenitBaru
    $timer.Interval = $script:intervalMenit * 60 * 1000
    Perbarui-MenuInterval
    Perbarui-TrayTooltip
    $tersimpan = Simpan-Konfigurasi

    $jamSekarang = Get-Date -Format 'HH:mm:ss'
    if ($script:popupTerbuka) {
        Write-Host "[$jamSekarang] Interval diubah menjadi $($script:intervalMenit) menit. Akan berlaku setelah popup saat ini ditutup."
        $pesanNotif = "Interval diubah menjadi $($script:intervalMenit) menit (berlaku setelah popup ditutup)."
    } elseif ($script:timerDijeda) {
        Write-Host "[$jamSekarang] Interval diubah menjadi $($script:intervalMenit) menit (timer masih dijeda)."
        $pesanNotif = "Interval diubah menjadi $($script:intervalMenit) menit (timer masih dijeda)."
    } else {
        $timer.Stop()
        $waktuBerikutnya = (Get-Date).AddMinutes($script:intervalMenit).ToString("HH:mm:ss")
        Write-Host "[$jamSekarang] Interval diubah menjadi $($script:intervalMenit) menit. Popup selanjutnya sekitar pukul $waktuBerikutnya..."
        $timer.Start()
        $pesanNotif = "Interval diubah menjadi $($script:intervalMenit) menit. Popup selanjutnya sekitar pukul $waktuBerikutnya."
    }

    if (-not $tersimpan) {
        $notifyIcon.ShowBalloonTip(
            3000,
            "Aktifitasku",
            "Interval aktif $($script:intervalMenit) menit untuk sesi ini, tetapi gagal menyimpan ke config.json.",
            [System.Windows.Forms.ToolTipIcon]::Warning
        )
    } elseif ($script:terminalTersembunyi) {
        $notifyIcon.ShowBalloonTip(
            2500,
            "Aktifitasku",
            $pesanNotif,
            [System.Windows.Forms.ToolTipIcon]::Info
        )
    }
}

Perbarui-TrayTooltip
$notifyIcon.Visible = $true

$contextMenu = New-Object System.Windows.Forms.ContextMenuStrip
$menuCatat = $contextMenu.Items.Add("Catat Aktifitas Sekarang")
$menuJeda = $contextMenu.Items.Add("Jeda Timer")

$script:menuInterval = New-Object System.Windows.Forms.ToolStripMenuItem("Ubah Interval")
$script:menuIntervalPresetItems = @()
foreach ($presetMenit in $script:intervalPresets) {
    $itemPreset = New-Object System.Windows.Forms.ToolStripMenuItem("$presetMenit menit")
    $itemPreset.Tag = [int]$presetMenit
    $itemPreset.Add_Click({
        param($sender, $e)
        $nilai = if ($null -ne $sender) { [int]$sender.Tag } else { [int]$this.Tag }
        Terapkan-Interval -MenitBaru $nilai
    })
    [void]$script:menuInterval.DropDownItems.Add($itemPreset)
    $script:menuIntervalPresetItems += $itemPreset
}
[void]$script:menuInterval.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$script:menuIntervalKustom = New-Object System.Windows.Forms.ToolStripMenuItem("Kustom...")
$script:menuIntervalKustom.Add_Click({
    $menitBaru = Tampilkan-DialogIntervalKustom
    if ($null -ne $menitBaru) {
        Terapkan-Interval -MenitBaru ([int]$menitBaru)
    }
})
[void]$script:menuInterval.DropDownItems.Add($script:menuIntervalKustom)
[void]$contextMenu.Items.Add($script:menuInterval)
Perbarui-MenuInterval

$menuRekap = $contextMenu.Items.Add("Buka Rekap Timesheet")
$menuTerminal = $contextMenu.Items.Add($(if ($script:terminalTersembunyi) { "Tampilkan Terminal" } else { "Sembunyikan Terminal" }))
$contextMenu.Items.Add("-") | Out-Null
$menuKeluar = $contextMenu.Items.Add("Keluar")
$notifyIcon.ContextMenuStrip = $contextMenu

function Jalankan-SiklusPopup {
    if ($script:popupTerbuka -or $script:dialogIntervalTerbuka) { return }
    $script:popupTerbuka = $true
    $timer.Stop()
    try {
        Tampilkan-Popup
    } finally {
        $script:popupTerbuka = $false
        if (-not $script:timerDijeda) {
            $waktuBerikutnya = (Get-Date).AddMinutes($script:intervalMenit).ToString("HH:mm:ss")
            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Siklus $($script:intervalMenit) menit dimulai. Popup selanjutnya sekitar pukul $waktuBerikutnya..."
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
        Perbarui-TrayTooltip
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Timer dijeda."
    } else {
        $menuJeda.Text = "Jeda Timer"
        Perbarui-TrayTooltip
        $waktuBerikutnya = (Get-Date).AddMinutes($script:intervalMenit).ToString("HH:mm:ss")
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
    if ($null -ne $script:dialogIntervalForm -and -not $script:dialogIntervalForm.IsDisposed) {
        $script:dialogIntervalForm.Close()
    }
    if ($null -ne $script:rekapForm -and -not $script:rekapForm.IsDisposed) {
        $script:rekapForm.Close()
    }
    $timer.Stop()
    $notifyIcon.Visible = $false
    $appContext.ExitThread()
})

if ($sembunyikanTerminal) {
    Set-TerminalVisible $false
    $notifyIcon.ShowBalloonTip(3000, "Aktifitasku", "Berjalan di System Tray (interval $($script:intervalMenit) menit). Klik kanan ikon untuk menu.", [System.Windows.Forms.ToolTipIcon]::Info)
}

$waktuMulai = (Get-Date).ToString("HH:mm:ss")
$waktuBerikutnya = (Get-Date).AddMinutes($script:intervalMenit).ToString("HH:mm:ss")
Write-Host "[$waktuMulai] Siklus perhitungan $($script:intervalMenit) menit dimulai."
Write-Host "           Popup selanjutnya diperkirakan muncul pukul $waktuBerikutnya..."
Write-Host "------------------------------------------------------"

$timer.Add_Tick({ Jalankan-SiklusPopup })
$timer.Start()

try {
    [System.Windows.Forms.Application]::Run($appContext)
} finally {
    if ($null -ne $script:dialogIntervalForm -and -not $script:dialogIntervalForm.IsDisposed) {
        $script:dialogIntervalForm.Close()
    }
    if ($null -ne $script:rekapForm -and -not $script:rekapForm.IsDisposed) {
        $script:rekapForm.Close()
        $script:rekapForm.Dispose()
    }
    $timer.Stop()
    $timer.Dispose()
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
    if ($null -ne $contextMenu) { $contextMenu.Dispose() }
    if ($null -ne $script:customAppIcon) { $script:customAppIcon.Dispose(); $script:customAppIcon = $null }
}