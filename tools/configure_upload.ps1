$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

Write-Host ''
Write-Host 'Vertical Frontier - one-time Roblox Open Cloud setup' -ForegroundColor Cyan
Write-Host 'The API key is typed invisibly and saved only to .env in this folder.'
Write-Host 'Do not send this key to anyone or commit .env to Git.'
Write-Host ''

$secureKey = Read-Host 'Paste Roblox Open Cloud API key' -AsSecureString
if ($secureKey.Length -lt 10) { throw 'The API key looks too short.' }
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureKey)
try {
    $apiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
}
finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
}

$creatorType = (Read-Host 'Asset owner: user or group [user]').Trim().ToLowerInvariant()
if ([string]::IsNullOrWhiteSpace($creatorType)) { $creatorType = 'user' }
if ($creatorType -notin @('user', 'group')) { throw 'Enter user or group.' }

$creatorId = (Read-Host 'Numeric User ID or Group ID that owns the Roblox experience').Trim()
if ($creatorId -notmatch '^\d+$') { throw 'Creator ID must contain digits only.' }

$workers = (Read-Host 'Parallel uploads [2]').Trim()
if ([string]::IsNullOrWhiteSpace($workers)) { $workers = '2' }
if ($workers -notmatch '^\d+$' -or [int]$workers -lt 1 -or [int]$workers -gt 4) {
    throw 'Workers must be a number from 1 to 4. Recommended: 2.'
}

$content = @(
    "ROBLOX_API_KEY=$apiKey"
    "ROBLOX_CREATOR_TYPE=$creatorType"
    "ROBLOX_CREATOR_ID=$creatorId"
    "UPLOAD_WORKERS=$workers"
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $root '.env'), $content + "`r`n", [System.Text.Encoding]::ASCII)
$apiKey = $null
$secureKey.Dispose()
Write-Host ''
Write-Host 'Saved .env successfully. You only need to do this once.' -ForegroundColor Green
Write-Host 'Next step: run upload_assets.bat.' -ForegroundColor Green
