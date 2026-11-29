#Requires -Version 7
# Turns a GitHub-hosted Windows runner into the destination of
# tests/windows_destination.rs: sshd on 127.0.0.1, the fixture accounts with
# initialized profiles, an administrator control key, a known-hosts file, and
# the requested default shell. It changes the machine (accounts, a service, the
# registry), so it refuses to run anywhere but a GitHub-hosted runner, which is
# discarded after the job. These operations provision a test server; they are
# not operations performed by the ssh-copy-id product.
#
# It writes SSH_COPY_ID_WINDOWS_PORT, SSH_COPY_ID_WINDOWS_KNOWN_HOSTS, and
# SSH_COPY_ID_WINDOWS_CONTROL_KEY to $env:GITHUB_ENV for the later test step.
param(
    [Parameter(Mandatory)]
    [ValidateSet('cmd', 'WindowsPowerShell', 'pwsh')]
    [string]$Shell,
    [Parameter(Mandatory)]
    [string]$WorkDirectory,
    [int]$Port = 22222
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'This script changes accounts and services; it runs only on a GitHub-hosted runner.'
}

$password = 'Fixture-Only_47!'
$openssh = Join-Path $env:WINDIR 'System32\OpenSSH'
$sshDir = Join-Path $env:ProgramData 'ssh'
$null = New-Item -ItemType Directory -Force $WorkDirectory
$WorkDirectory = (Resolve-Path -LiteralPath $WorkDirectory).Path
$knownHosts = Join-Path $WorkDirectory 'known_hosts'
$controlKey = Join-Path $WorkDirectory 'control_key'

function Invoke-Native([string]$What, [scriptblock]$Command) {
    $output = & $Command 2>&1
    if ($LASTEXITCODE -ne 0) { throw "$What failed ($LASTEXITCODE): $output" }
    $output
}

Write-Output 'OpenSSH Server'
if (-not (Get-Service -Name sshd -ErrorAction SilentlyContinue)) {
    $capability = Get-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0'
    $installation = Add-WindowsCapability -Online -Name $capability.Name
    if ($installation.RestartNeeded) { throw 'OpenSSH Server needs a restart to finish installing.' }
}
$sshdConfig = Join-Path $sshDir 'sshd_config'
if (-not (Test-Path -LiteralPath $sshdConfig)) {
    # The first start writes sshd_config and the host keys.
    Start-Service -Name sshd
    Stop-Service -Name sshd
}
# The port changes, and fixtureuser also reads the key file outside the profile
# that v11 and v12 target. The rest of the default configuration, its
# administrator key-file Match block included, is what the tests expect.
$config = [IO.File]::ReadAllText($sshdConfig) -replace '(?m)^#?Port\s+\d+\s*$', "Port $Port"
if ($config -notmatch '(?m)^Match User fixtureuser') {
    $config = $config.TrimEnd() + "`n`nMatch User fixtureuser`n       AuthorizedKeysFile .ssh/authorized_keys C:/ssh-copy-id-w08/keys`n"
}
[IO.File]::WriteAllText($sshdConfig, $config, [Text.UTF8Encoding]::new($false))
Invoke-Native 'sshd -t' { & (Join-Path $openssh 'sshd.exe') -t } | Out-Null
Restart-Service -Name sshd

Write-Output 'Accounts'
$secure = ConvertTo-SecureString $password -AsPlainText -Force
foreach ($account in @(
        @{ Name = 'fixtureadmin'; Group = 'S-1-5-32-544' },
        @{ Name = 'fixtureuser'; Group = 'S-1-5-32-545' })) {
    if (-not (Get-LocalUser -Name $account.Name -ErrorAction SilentlyContinue)) {
        New-LocalUser -Name $account.Name -Password $secure -PasswordNeverExpires | Out-Null
    }
    $group = Get-LocalGroup -SID $account.Group
    $user = Get-LocalUser -Name $account.Name
    if (-not (Get-LocalGroupMember -Group $group.Name | Where-Object { $_.SID -eq $user.SID })) {
        Add-LocalGroupMember -Group $group.Name -Member $user
    }
}
# Where OpenSSH ships with `AllowGroups administrators "openssh users"`, as on
# Windows Server, a standard user logs in only as a member of OpenSSH Users.
$opensshUsers = Get-LocalGroup -Name 'OpenSSH Users' -ErrorAction SilentlyContinue
if ($opensshUsers -and -not (Get-LocalGroupMember -Group $opensshUsers.Name | Where-Object { $_.Name -like '*\fixtureuser' })) {
    Add-LocalGroupMember -Group $opensshUsers.Name -Member 'fixtureuser'
}

Write-Output 'Known hosts'
$deadline = (Get-Date).AddSeconds(60)
while (-not (Test-NetConnection -ComputerName 127.0.0.1 -Port $Port -InformationLevel Quiet -WarningAction SilentlyContinue)) {
    if ((Get-Date) -gt $deadline) { throw "sshd is not listening on port $Port." }
    Start-Sleep -Seconds 1
}
# The host keys are read from this machine's files, not from the network.
$entries = Get-ChildItem -LiteralPath $sshDir -Filter 'ssh_host_*_key.pub' | ForEach-Object {
    "[127.0.0.1]:$Port " + [IO.File]::ReadAllText($_.FullName).Trim()
}
[IO.File]::WriteAllText($knownHosts, ($entries -join "`n") + "`n", [Text.UTF8Encoding]::new($false))

Write-Output 'Profiles'
# A password logon through sshd loads, and so creates, each account's profile,
# as signing in once through a console does for the dockur guest.
$askpass = Join-Path $WorkDirectory 'askpass.cmd'
Set-Content -LiteralPath $askpass -Value "@echo $password" -Encoding ascii
try {
    $env:SSH_ASKPASS = $askpass
    $env:SSH_ASKPASS_REQUIRE = 'force'
    foreach ($name in 'fixtureadmin', 'fixtureuser') {
        try {
            Invoke-Native "the first logon of $name" {
                & (Join-Path $openssh 'ssh.exe') -F none -T -p $Port -o PreferredAuthentications=password `
                    -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 -o StrictHostKeyChecking=yes `
                    -o "UserKnownHostsFile=$knownHosts" -o ConnectTimeout=10 "$name@127.0.0.1" exit
            } | Out-Null
        } catch {
            Write-Output 'sshd_config, without comments:'
            Get-Content -LiteralPath $sshdConfig | Where-Object { $_ -match '^\s*[^#\s]' } | ForEach-Object { "  $_" }
            Write-Output 'sshd events:'
            Get-WinEvent -LogName 'OpenSSH/Operational' -MaxEvents 15 -ErrorAction SilentlyContinue |
                ForEach-Object { "  $($_.Message)" }
            throw
        }
        if (-not (Test-Path -LiteralPath "C:\Users\$name")) { throw "The profile of $name is not C:\Users\$name." }
    }
} finally {
    $env:SSH_ASKPASS = $null
    $env:SSH_ASKPASS_REQUIRE = $null
    Remove-Item -LiteralPath $askpass -ErrorAction SilentlyContinue
}

Write-Output 'Control key'
if (-not (Test-Path -LiteralPath $controlKey)) {
    Invoke-Native 'ssh-keygen' { & (Join-Path $openssh 'ssh-keygen.exe') -q -t ed25519 -N '' -C control -f $controlKey } | Out-Null
}
$adminKeys = Join-Path $sshDir 'administrators_authorized_keys'
[IO.File]::WriteAllText($adminKeys, [IO.File]::ReadAllText("$controlKey.pub").Trim() + "`n", [Text.UTF8Encoding]::new($false))
Invoke-Native 'icacls' { icacls.exe $adminKeys /inheritance:r /grant:r '*S-1-5-32-544:F' '*S-1-5-18:F' } | Out-Null

Write-Output "Default shell: $Shell"
$shellPath = switch ($Shell) {
    'cmd' { $null }
    'WindowsPowerShell' { Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    'pwsh' { Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe' }
}
$registry = 'HKLM:\SOFTWARE\OpenSSH'
if ($null -eq $shellPath) {
    Remove-ItemProperty -Path $registry -Name DefaultShell -ErrorAction SilentlyContinue
} else {
    if (-not (Test-Path -LiteralPath $shellPath)) { throw "The shell is missing: $shellPath" }
    New-ItemProperty -Path $registry -Name DefaultShell -Value $shellPath -PropertyType String -Force | Out-Null
}

Write-Output 'Check'
# The control key reaches fixtureadmin as the tests use it, whatever the shell.
$encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes('[Environment]::UserName'))
$reply = Invoke-Native 'the control key logon' {
    & (Join-Path $openssh 'ssh.exe') -F none -T -p $Port -i $controlKey -o IdentitiesOnly=yes -o IdentityAgent=none `
        -o BatchMode=yes -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$knownHosts" -o ConnectTimeout=10 `
        fixtureadmin@127.0.0.1 powershell.exe -NoProfile -NonInteractive -EncodedCommand $encoded
}
if ("$reply".Trim() -ne 'fixtureadmin') { throw "The control key logged in as '$reply'." }
Write-Output "  the control key logs in as fixtureadmin"
Write-Output "  client: $(& (Join-Path $openssh 'ssh.exe') -V 2>&1)"
Write-Output "  server: $((Get-Item (Join-Path $openssh 'sshd.exe')).VersionInfo.FileVersion)"
Write-Output "  os: $((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)"

if ($env:GITHUB_ENV) {
    Add-Content -LiteralPath $env:GITHUB_ENV -Encoding utf8 -Value @(
        "SSH_COPY_ID_WINDOWS_PORT=$Port",
        "SSH_COPY_ID_WINDOWS_KNOWN_HOSTS=$knownHosts",
        "SSH_COPY_ID_WINDOWS_CONTROL_KEY=$controlKey")
}
