[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Archive,
    [Parameter(Mandatory)][string]$InventoryDirectory,
    [Parameter(Mandatory)][string]$Gpg,
    [switch]$AskInConsole,
    [string]$SelectionFile,
    [string]$Python,
    [string]$PythonModules,
    [string]$ProbeReleaseKeyring
)

$ErrorActionPreference = 'Stop'
$archivePath = (Get-Item -LiteralPath $Archive).FullName
$gpgPath = (Get-Item -LiteralPath $Gpg).FullName
$directory = (Get-Item -LiteralPath $InventoryDirectory).FullName
$msysGpg = Test-Path -LiteralPath (Join-Path (Split-Path -Parent $gpgPath) 'msys-2.0.dll')
if ($ProbeReleaseKeyring -and ($SelectionFile -or !$AskInConsole -or !$Python -or !$PythonModules)) {
    throw 'A prova requer chaveiro público, console interativo e Python com zstandard, sem lista de seleção.'
}
$manifest = Join-Path (Split-Path -Parent $archivePath) 'SHA256SUMS'
$name = [regex]::Escape([IO.Path]::GetFileName($archivePath))
$rows = @(Get-Content -LiteralPath $manifest | Where-Object {
    $_ -match "^([0-9a-fA-F]{64}) [ *](?:\./)?$name$"
})
if ($rows.Count -ne 1) { throw 'O manifesto deve identificar o arquivo exatamente uma vez.' }
$expected = $rows[0].Substring(0, 64)
Write-Host 'Conferindo o SHA-256 do backup. Aguarde o término antes da entrada da senha.'
if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ine $expected) {
    throw 'SHA-256 do backup diverge do manifesto.'
}

function Start-Reader([string]$Executable, [string]$Arguments, [bool]$ReadInput) {
    $info = [Diagnostics.ProcessStartInfo]::new($Executable, $Arguments)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $ReadInput
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    [Diagnostics.Process]::Start($info)
}

function Convert-GpgPath([string]$Path) {
    if (!$msysGpg) { return $Path }
    if ($Path -notmatch '^([A-Za-z]):\\(.+)$') {
        throw 'O GnuPG MSYS exige caminhos em volumes locais.'
    }
    '/{0}/{1}' -f $Matches[1].ToLowerInvariant(), ($Matches[2] -replace '\\', '/')
}

$scratch = Join-Path $directory ('auditoria-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch | Out-Null
$gpgHome = Join-Path $scratch 'gnupg'
New-Item -ItemType Directory -Path $gpgHome | Out-Null
$extracted = $null
$probeKey = $null
$readerPath = Join-Path $env:WINDIR 'System32\tar.exe'
$tarArguments = '--ignore-zeros -tvf -'
if ($SelectionFile) {
    $selection = (Get-Item -LiteralPath $SelectionFile).FullName
    $members = @(Get-Content -LiteralPath $selection -Encoding UTF8)
    if (!$members.Count) { throw 'Seleção vazia.' }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($member in $members) {
        if ($member -notmatch '^[A-Za-z0-9_+@=.-]+(/[A-Za-z0-9_+@=.-]+)*$' -or
            ($member -split '/') -contains '..' -or ($member -split '/') -contains '.' -or
            $member -match '(?i)(^|/)(?:private-keys-v1\.d|\.ssh)(?:/|$)|\.(?:key|gpg-agent|env)$|(?:password|passphrase|secring|signing-keys)' -or
            !$seen.Add($member)) {
            throw 'A seleção contém um caminho inseguro, privado ou duplicado.'
        }
    }
    $extracted = Join-Path $scratch 'artefatos'
    New-Item -ItemType Directory -Path $extracted | Out-Null
    if (!$Python -or !$PythonModules) {
        throw 'Informe o Python e o diretório do módulo zstandard para a extração seletiva.'
    }
    $readerPath = (Get-Item -LiteralPath $Python).FullName
    $modulePath = (Get-Item -LiteralPath $PythonModules).FullName
    $extractor = Join-Path $PSScriptRoot 'extract-audit-selection.py'
    $tarArguments = '-I -B "{0}" "{1}" "{2}" "{3}"' -f $extractor, $selection, $extracted, $modulePath
} elseif ($ProbeReleaseKeyring) {
    $probeRing = Convert-GpgPath (Get-Item -LiteralPath $ProbeReleaseKeyring).FullName
    $probeHome = Convert-GpgPath $gpgHome
    $fingerprint = 'B1255EF273E6A0F233F08B7EC0030E9C3EC07340'
    $public = @(& $gpgPath --no-options --batch --no-autostart --homedir $probeHome `
        --with-colons --with-keygrip --show-keys $probeRing)
    if ($LASTEXITCODE -ne 0) { throw 'Falha na leitura do chaveiro público da release.' }
    $primary = @($public | Where-Object { $_ -match '^(?:pub|fpr|grp):' } | Select-Object -First 3)
    if ($primary.Count -ne 3 -or $primary[1] -notmatch "^fpr:::::::::${fingerprint}:" -or
        $primary[2] -notmatch '^grp:::::::::([0-9A-F]{40}):' -or
        @($public | Where-Object { $_ -match '^pub:' }).Count -ne 1) {
        throw 'O chaveiro público não corresponde à identidade da release arquivada.'
    }
    $keygrip = ($primary[2] -split ':')[9]
    $probeKey = "var/tmp/prata-inputs/release-signing/private-keys-v1.d/$keygrip.key"
    $readerPath = (Get-Item -LiteralPath $Python).FullName
    $modulePath = (Get-Item -LiteralPath $PythonModules).FullName
    $extractor = Join-Path $PSScriptRoot 'extract-audit-selection.py'
    $tarArguments = '-I -B "{0}" --release-probe "{1}" "{2}" "{3}"' -f $extractor, $probeKey, $modulePath, $gpgHome
}
$partial = Join-Path $scratch 'inventario.partial'
$destination = Join-Path $scratch 'inventario.txt'
$output = if ($probeKey) { [IO.MemoryStream]::new() } else { [IO.File]::Open($partial, [IO.FileMode]::CreateNew) }
$decrypt = $null
$list = $null
try {
    $list = Start-Reader $readerPath $tarArguments $true
    $listErrors = $list.StandardError.ReadToEndAsync()
    $readInventory = $list.StandardOutput.BaseStream.CopyToAsync($output)
    $inputMode = ''
    if ($AskInConsole) {
        $password = Read-Host 'Senha do backup (entrada local protegida)' -AsSecureString
        $inputMode = '--batch --pinentry-mode loopback --passphrase-fd 0'
    }
    $arguments = '--no-options --homedir "{0}" --no-symkey-cache {1} --status-fd 2 --decrypt -- "{2}"' -f
        (Convert-GpgPath $gpgHome), $inputMode, (Convert-GpgPath $archivePath)
    $decrypt = Start-Reader $gpgPath $arguments $AskInConsole.IsPresent
    $status = $decrypt.StandardError.ReadToEndAsync()
    if ($AskInConsole) {
        $secret = [Runtime.InteropServices.Marshal]::SecureStringToGlobalAllocUnicode($password)
        $utf8 = [Text.UTF8Encoding]::new($false)
        $writer = [IO.StreamWriter]::new($decrypt.StandardInput.BaseStream, $utf8)
        try {
            for ($index = 0; $index -lt $password.Length; $index++) {
                $char = [char]([Runtime.InteropServices.Marshal]::ReadInt16($secret, 2 * $index) -band 0xFFFF)
                if ($char -eq [char]10 -or $char -eq [char]13) { throw 'A senha deve ocupar uma linha.' }
                $writer.Write($char)
            }
            $writer.Write([char]10)
        } finally {
            $writer.Dispose()
            [Runtime.InteropServices.Marshal]::ZeroFreeGlobalAllocUnicode($secret)
            $password.Dispose()
        }
    }
    try {
        $decrypt.StandardOutput.BaseStream.CopyTo($list.StandardInput.BaseStream)
    } finally {
        $list.StandardInput.Close()
    }
    $decrypt.WaitForExit()
    $list.WaitForExit()
    $null = $readInventory.GetAwaiter().GetResult()
    if ($decrypt.ExitCode -ne 0 -or $list.ExitCode -ne 0 -or
        $status.Result -notmatch '(?m)^\[GNUPG:\] DECRYPTION_OKAY\r?$' -or
        (!$extracted -and !$probeKey -and $output.Length -eq 0)) {
        $codes = [regex]::Matches($status.Result, '(?m)^\[GNUPG:\] ([A-Z_]+)') |
            ForEach-Object { $_.Groups[1].Value }
        $reason = [regex]::Match($status.Result, 'No pinentry|No such file or directory|Permission denied|File name too long|No secret key|Invalid passphrase|Bad session key|Operation cancelled', 'IgnoreCase').Value
        throw "Inventario rejeitado. GnuPG=$($decrypt.ExitCode), tar=$($list.ExitCode), etapas=$($codes -join ','), motivo=$reason."
    }
    $null = $listErrors.Result
    if ($probeKey) {
        & (Join-Path $PSScriptRoot 'test-release-signing-windows.ps1') `
            -Gpg $gpgPath -Directory $gpgHome -GpgHome $probeHome -PublicRing $probeRing `
            -Fingerprint $fingerprint -Keygrip $keygrip -ProtectedKey $output
    }
} finally {
    if ($probeKey) {
        $protectedBuffer = $output.GetBuffer()
        [Array]::Clear($protectedBuffer, 0, $protectedBuffer.Length)
    }
    $output.Dispose()
    foreach ($process in @($decrypt, $list)) {
        if ($null -ne $process) {
            if (!$process.HasExited) { $process.Kill() }
            $process.Dispose()
        }
    }
}
if ($probeKey) {
    return
} elseif ($extracted) {
    $count = (Get-Content -LiteralPath $partial -Raw).Trim()
    if ($count -ne [string]$members.Count) { throw 'A contagem dos membros extraídos diverge da seleção.' }
    Set-Content -LiteralPath (Join-Path $scratch 'EXTRACAO_VERIFICADA') -Value $expected -Encoding ascii
    Write-Output $extracted
} else {
    Move-Item -LiteralPath $partial -Destination $destination
    Write-Output $destination
}
