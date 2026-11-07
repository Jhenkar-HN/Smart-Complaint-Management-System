# firewall_open_8000.ps1 - Let a phone on the same Wi-Fi reach the API on TCP port 8000.
# Adds one inbound allow rule, for the Private network profile only. Needs Administrator, and asks
# for it (a Windows UAC prompt) if it was not started that way.
#
# Usage: .\firewall_open_8000.ps1           Add the rule (does nothing if it already exists)
#        .\firewall_open_8000.ps1 -Remove   Remove the rule

param([switch]$Remove)

$RuleName = "Smart Campus API (TCP 8000)"

$identity = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[*] Administrator rights are needed. Windows will ask for permission..."
    $arguments = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-NoExit", "-File", "`"$PSCommandPath`"")
    if ($Remove) { $arguments += "-Remove" }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $arguments
    exit
}

if ($Remove) {
    if (Get-NetFirewallRule -DisplayName $RuleName -ErrorAction SilentlyContinue) {
        Remove-NetFirewallRule -DisplayName $RuleName
        Write-Host "[OK] Removed firewall rule: $RuleName"
    } else {
        Write-Host "[OK] Nothing to remove: rule not found"
    }
    exit
}

if (Get-NetFirewallRule -DisplayName $RuleName -ErrorAction SilentlyContinue) {
    Write-Host "[OK] Firewall rule already exists: $RuleName"
} else {
    New-NetFirewallRule -DisplayName $RuleName -Direction Inbound -Action Allow `
        -Protocol TCP -LocalPort 8000 -Profile Private | Out-Null
    Write-Host "[OK] Added firewall rule: $RuleName (Private networks only)"
}

# A Private-only rule does nothing while the connected network is marked Public
$public = Get-NetConnectionProfile | Where-Object { $_.NetworkCategory -eq 'Public' }
foreach ($network in $public) {
    Write-Host "[!] '$($network.InterfaceAlias)' is marked Public, so this rule does not apply to it."
    Write-Host "    On a network you trust, mark it Private with:"
    Write-Host "    Set-NetConnectionProfile -InterfaceAlias '$($network.InterfaceAlias)' -NetworkCategory Private"
}
