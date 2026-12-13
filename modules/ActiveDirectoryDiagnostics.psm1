#requires -Version 5.1
function Get-ADClientDiagnostic {
    [CmdletBinding()]
    param()
    $system = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    [pscustomobject]@{ Check='DomainMembership'; Status='Collected'; Detail=$system.Domain; Value=$system.PartOfDomain }
    if (-not $system.PartOfDomain) {
        [pscustomobject]@{ Check='ADClient'; Status='Skipped'; Detail='Workgroup or non-AD joined endpoint'; Value=$null }
        return
    }
    try {
        $records = @(Resolve-DnsName -Name ('_ldap._tcp.dc._msdcs.' + $system.Domain) -Type SRV -DnsOnly -ErrorAction Stop)
        foreach ($record in $records | Where-Object Type -eq 'SRV') {
            [pscustomobject]@{ Check='DCLocatorDNS'; Status='Collected'; Detail=$record.NameTarget; Value=$record.Port }
        }
    } catch { [pscustomobject]@{ Check='DCLocatorDNS'; Status='Error'; Detail=$_.Exception.Message; Value=$null } }
    try {
        $output = & nltest.exe ( '/dsgetdc:' + $system.Domain ) 2>&1
        $exitCode = $LASTEXITCODE
        [pscustomobject]@{ Check='DCLocator'; Status=$(if ($exitCode -eq 0) {'Collected'} else {'Error'}); Detail=($output -join [Environment]::NewLine); Value=$exitCode }
    } catch { [pscustomobject]@{ Check='DCLocator'; Status='Error'; Detail=$_.Exception.Message; Value=$null } }
    if ($system.DomainRole -in 4,5) {
        [pscustomobject]@{ Check='SecureChannel'; Status='Skipped'; Detail='Test-ComputerSecureChannel is unreliable on domain controllers; use DC-specific diagnostics'; Value=$null }
    } else {
        try {
            $healthy = Test-ComputerSecureChannel -ErrorAction Stop
            [pscustomobject]@{ Check='SecureChannel'; Status=$(if ($healthy) {'Healthy'} else {'Investigate'}); Detail='Read-only test; no repair performed'; Value=$healthy }
        } catch { [pscustomobject]@{ Check='SecureChannel'; Status='Error'; Detail=$_.Exception.Message; Value=$null } }
    }
    try {
        $service = Get-Service -Name Netlogon -ErrorAction Stop
        [pscustomobject]@{ Check='Netlogon'; Status='Collected'; Detail='Local service status'; Value=[string]$service.Status }
    } catch { [pscustomobject]@{ Check='Netlogon'; Status='Error'; Detail=$_.Exception.Message; Value=$null } }
}
Export-ModuleMember -Function Get-ADClientDiagnostic
