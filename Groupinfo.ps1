
cls
Import-Module ActiveDirectory

$again = 'Y'

do {
    cls
    $skipToNext = $false
    $selection = $null

    $inputName = Read-Host "`nEnter part of the AD group name"
    Write-Host ""

    $groups = @(Get-ADGroup -Filter "Name -like '*$inputName*'" -Properties Name | Sort-Object)

    if ($groups.Count -eq 0) {
        Write-Host "No matching groups found." -ForegroundColor Red
        continue
    }

    $groupMap = @{}

    for ($i = 0; $i -lt $groups.Count; $i++) {
        $index = $i + 1
        $groupMap[$index] = $groups[$i]
        Write-Host "$index. $($groups[$i].Name)"

        if ($index % 50 -eq 0 -and $index -ne $groups.Count) {
            $response = Read-Host "`nPress Enter to continue listing, enter group number to select, or type Q to return to search"

            if ($response -match '^(Q|q)$') {
                Write-Host "`nReturning to search menu..." -ForegroundColor Cyan
                $skipToNext = $true
                break
            }
            elseif ($response -match '^\d+$' -and $groupMap.ContainsKey([int]$response)) {
                $selection = $response
                break
            }

            Write-Host ""
        }
    }

    if ($skipToNext) {
        $again = 'Y'
        continue
    }

    if (-not $selection) {
        $selection = Read-Host "`nEnter the number of the group you want to view"
    }

    cls

    if ($selection -match '^\d+$' -and $groupMap.ContainsKey([int]$selection)) {
        $selectedGroup = $groupMap[[int]$selection]
        $groupDetails = Get-ADGroup -Identity $selectedGroup.DistinguishedName -Properties ManagedBy, Description, GroupCategory

        $owner = $null
        if ($groupDetails.ManagedBy) {
            try {
                $owner = Get-ADUser -Identity $groupDetails.ManagedBy -Properties DisplayName, sAMAccountName
            } catch {
                $owner = Get-ADObject -Identity $groupDetails.ManagedBy -Properties Name
            }
        }

        Write-Host "`nGroup: $($selectedGroup.Name)" -ForegroundColor Cyan

        if ($owner) {
            $ownerName = if ($owner.PSObject.Properties["DisplayName"] -and $owner.DisplayName) {
                $owner.DisplayName
            } else {
                $owner.Name
            }
            Write-Host "Owner: $ownerName ($($owner.sAMAccountName))" -ForegroundColor Yellow
        } else {
            Write-Host "Owner: No owner listed" -ForegroundColor Red
        }
        if ($groupDetails.GroupCategory) {
            Write-Host "Group Type: $($groupDetails.GroupCategory)" -ForegroundColor Blue
        } else {
            Write-Host "Group Type: N/A"
        }

        if ($groupDetails.Description) {
            Write-Host "Description: $($groupDetails.Description)`n"
        } else {
            Write-Host "Description: N/A`n"
        }

        try {
            $members = Get-ADGroupMember -Identity $selectedGroup.DistinguishedName -Recursive |
                Where-Object { $_.objectClass -eq 'user' }

            if (-not $members) {
                Write-Host "No user members found." -ForegroundColor Yellow
            } else {
                $userDNs = $members | Select-Object -ExpandProperty DistinguishedName
                $filterParts = $userDNs | ForEach-Object { "(distinguishedName=$($_))" }
                $ldapFilter = "(|$($filterParts -join ''))"

                $users = Get-ADUser -LDAPFilter $ldapFilter -Properties DisplayName, sAMAccountName, Description

                $exportList = $users | Sort-Object sAMAccountName | Select-Object `
                    @{Name = "Full Name"; Expression = { $_.DisplayName } },
                    @{Name = "Username"; Expression = { $_.sAMAccountName } },
                    @{Name = "Description"; Expression = {
                        if ($_.Description) { $_.Description } else { "N/A" }
                    }}

                Write-Host "`nGroup Members:" -ForegroundColor Green
                $exportList | Format-Table -AutoSize

                $exportChoice = Read-Host "`nWould you like to export this list to CSV? (Y/N)"
                if ($exportChoice -match '^(Y|y)$') {
                    $defaultPath = "$env:USERPROFILE\Desktop\$($selectedGroup.Name)_Members.csv"
                    $exportPath = Read-Host "Enter path to save CSV file [`$defaultPath`]"

                    if ([string]::IsNullOrWhiteSpace($exportPath)) {
                        $exportPath = $defaultPath
                    }

                    try {
                        $exportList | Export-Csv -Path $exportPath -NoTypeInformation -Encoding UTF8
                        Write-Host "`nExported to: $exportPath" -ForegroundColor Cyan
                    } catch {
                        Write-Host "`nFailed to export: $_" -ForegroundColor Red
                    }
                }
            }
        } catch {
            Write-Host "Error retrieving group members: $_" -ForegroundColor Red
        }
    } else {
        Write-Host "Invalid selection." -ForegroundColor Red
    }

    $again = Read-Host "`nWould you like to search again? (Y/N)"

} while ($again -match '^(Y|y)$')

cls
