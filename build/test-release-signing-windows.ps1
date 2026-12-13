[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Gpg,
    [Parameter(Mandatory)][string]$Directory,
    [Parameter(Mandatory)][string]$GpgHome,
    [Parameter(Mandatory)][string]$PublicRing,
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-F]{40}$')][string]$Fingerprint,
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-F]{40}$')][string]$Keygrip,
    [Parameter(Mandatory)][IO.MemoryStream]$ProtectedKey
)

$ErrorActionPreference = 'Stop'
$bin = Split-Path -Parent $Gpg
$verify = (Get-Item -LiteralPath (Join-Path $bin 'gpgv.exe')).FullName
$conf = (Get-Item -LiteralPath (Join-Path $bin 'gpgconf.exe')).FullName
$privateDir = Join-Path $Directory 'private-keys-v1.d'
$privateKey = Join-Path $privateDir "$Keygrip.key"
$nonce = Join-Path $Directory 'desafio.txt'
$signature = Join-Path $Directory 'desafio.sig'
$agentConfig = Join-Path $Directory 'gpg-agent.conf'
if (Test-Path -LiteralPath $privateDir) { throw 'A prova exige um diretório GnuPG novo.' }

$archiveStatus = @(& $verify --homedir $GpgHome --keyring $PublicRing --status-fd 1 `
    "$GpgHome/signing-test.txt.sig" "$GpgHome/signing-test.txt" 2>$null)
if ($LASTEXITCODE -eq 0 -and $archiveStatus.Where({ $_ -match "^\[GNUPG:\] VALIDSIG $Fingerprint " })) {
    Write-Output "ASSINATURA_HISTORICA_VERIFICADA $Fingerprint"
}
if ($ProtectedKey.Length -eq 0) {
    throw 'O ensaio Windows aceita somente um objeto de chave com senha. Use GnuPG em tmpfs Linux para inspecionar o formato.'
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
$acl = [Security.AccessControl.DirectorySecurity]::new()
$acl.SetAccessRuleProtection($true, $false)
$rule = [Security.AccessControl.FileSystemAccessRule]::new($identity, 'FullControl',
    'ContainerInherit,ObjectInherit', 'None', 'Allow')
$acl.AddAccessRule($rule)
Set-Acl -LiteralPath $Directory -AclObject $acl

try {
    & $conf --homedir $GpgHome --kill gpg-agent
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível isolar o agente GnuPG.' }
    $options = @('no-allow-external-cache', 'default-cache-ttl 0', 'max-cache-ttl 0')
    if ((Test-Path -LiteralPath (Join-Path $bin 'msys-2.0.dll')) -and
        (Test-Path -LiteralPath (Join-Path $bin 'pinentry-w32.exe'))) {
        $options += 'pinentry-program /usr/bin/pinentry-w32.exe'
    }
    Set-Content -LiteralPath $agentConfig -Value $options -Encoding ascii
    New-Item -ItemType Directory -Path $privateDir | Out-Null
    $file = [IO.File]::Open($privateKey, [IO.FileMode]::CreateNew)
    try { $ProtectedKey.WriteTo($file) } finally { $file.Dispose() }
    Set-Content -LiteralPath $nonce -Value ('PrataOS signing probe ' + [guid]::NewGuid().ToString('N')) -Encoding ascii
    & $Gpg --no-options --homedir $GpgHome --batch --import $PublicRing 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'Falha na importação da chave pública para o ensaio.' }

    Write-Host 'Digite a senha da chave GPG somente no Pinentry. O desafio é local e descartável.'
    $status = @(& $Gpg --no-options --homedir $GpgHome --pinentry-mode default --status-fd 1 `
        --local-user "$Fingerprint!" --output "$GpgHome/desafio.sig" --detach-sign "$GpgHome/desafio.txt" 2>$null)
    if ($LASTEXITCODE -ne 0 -or !$status.Where({ $_ -match '^\[GNUPG:\] SIG_CREATED ' })) {
        throw 'O desafio não foi assinado. Confira se a senha ou o Pinentry estão disponíveis.'
    }
    $status = @(& $verify --homedir $GpgHome --keyring $PublicRing --status-fd 1 `
        "$GpgHome/desafio.sig" "$GpgHome/desafio.txt" 2>$null)
    if ($LASTEXITCODE -ne 0 -or !$status.Where({ $_ -match "^\[GNUPG:\] VALIDSIG $Fingerprint " })) {
        throw 'A assinatura do desafio não conferiu com o fingerprint da release.'
    }
} finally {
    & $conf --homedir $GpgHome --kill gpg-agent
    foreach ($file in @($privateKey, $nonce, $signature, $agentConfig)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    if (Test-Path -LiteralPath $privateKey) { throw 'O objeto de chave protegida permaneceu no diretório isolado.' }
}
Set-Content -LiteralPath (Join-Path $Directory 'PROVA_ASSINATURA_VERIFICADA') -Value $Fingerprint -Encoding ascii
Write-Output "PROVA_ASSINATURA_VERIFICADA $Fingerprint"
