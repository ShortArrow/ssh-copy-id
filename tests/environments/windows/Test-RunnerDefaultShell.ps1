#Requires -Version 7
# Checks that sshd runs a command in the default shell the job asked for, by
# sending one line whose answer differs in each shell: cmd.exe expands only
# %OS%, and the two PowerShells expand only $(...), to their edition. Fails
# when the answer is another shell's or none of them. Reads the fixture from
# the variables Initialize-RunnerFixture.ps1 writes.
param(
    [Parameter(Mandatory)]
    [ValidateSet('cmd', 'WindowsPowerShell', 'pwsh')]
    [string]$Shell
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$line = 'echo "%OS%:$($PSVersionTable.PSEdition)"'
$answers = [ordered]@{
    cmd = '"Windows_NT:$($PSVersionTable.PSEdition)"'
    WindowsPowerShell = '%OS%:Desktop'
    pwsh = '%OS%:Core'
}

$ssh = Join-Path $env:WINDIR 'System32\OpenSSH\ssh.exe'
$reply = & $ssh -F none -T -p $env:SSH_COPY_ID_WINDOWS_PORT -i $env:SSH_COPY_ID_WINDOWS_CONTROL_KEY `
    -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o StrictHostKeyChecking=yes `
    -o "UserKnownHostsFile=$env:SSH_COPY_ID_WINDOWS_KNOWN_HOSTS" -o ConnectTimeout=10 `
    fixtureadmin@127.0.0.1 $line 2>&1
if ($LASTEXITCODE -ne 0) { throw "The probe connection failed ($LASTEXITCODE): $reply" }
$reply = "$reply".Trim()

$ran = @($answers.Keys | Where-Object { $answers[$_] -ceq $reply })
if ($ran.Count -ne 1 -or $ran[0] -ne $Shell) {
    $which = if ($ran.Count -eq 1) { $ran[0] } else { 'no known shell' }
    throw "sshd ran the probe in $which, not $Shell; it answered: $reply"
}
Write-Output "sshd runs commands in ${Shell}: $line answered $reply"
