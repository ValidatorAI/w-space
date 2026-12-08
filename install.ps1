param(
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$EnvFile = Join-Path $ScriptDir ".env"
$ComposeFile = Join-Path $ScriptDir "docker-compose.build.yml"

if (-not (Test-Path $ComposeFile)) {
    throw "Compose file not found: $ComposeFile"
}

function Set-OrKeepEnvValue {
    param(
        [string]$Key,
        [string]$Value
    )

    if (-not (Test-Path $EnvFile)) {
        New-Item -Path $EnvFile -ItemType File -Force | Out-Null
    }

    $lines = @()
    if (Test-Path $EnvFile) {
        $lines = Get-Content -Path $EnvFile
    }

    $existing = $lines | Where-Object { $_ -match "^$([regex]::Escape($Key))=" }
    if ($existing) {
        $existingValue = ($existing | Select-Object -First 1).Split("=", 2)[1]
        if (-not [string]::IsNullOrWhiteSpace($existingValue)) {
            return
        }
        $updated = @()
        foreach ($line in $lines) {
            if ($line -match "^$([regex]::Escape($Key))=") {
                $updated += "$Key=$Value"
            }
            else {
                $updated += $line
            }
        }
        Set-Content -Path $EnvFile -Value $updated
        return
    }

    Add-Content -Path $EnvFile -Value "$Key=$Value"
}

function New-RandomToken {
    param(
        [int]$Bytes = 32
    )

    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $randomBytes = New-Object byte[] $Bytes
    $rng.GetBytes($randomBytes)
    $rng.Dispose()
    return [System.Convert]::ToBase64String($randomBytes)
}

function New-HexToken {
    param(
        [int]$Bytes = 32
    )

    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $randomBytes = New-Object byte[] $Bytes
    $rng.GetBytes($randomBytes)
    $rng.Dispose()
    return ([System.BitConverter]::ToString($randomBytes) -replace '-', '').ToLowerInvariant()
}

function Get-EnvValue {
    param([string]$Key)

    if (-not (Test-Path $EnvFile)) { return $null }

    foreach ($line in Get-Content -Path $EnvFile) {
        if ($line -match "^$([regex]::Escape($Key))=") {
            return ($line.Split("=", 2))[1]
        }
    }

    return $null
}

function New-InfisicalFallbackValue {
    param([string]$Label = 'local')
    return "$Label-$([System.Guid]::NewGuid().ToString('N').Substring(0, 12))"
}

function Read-OptionalValue {
    param(
        [string]$Prompt,
        [string]$Default
    )

    if (-not $Host.UI.RawUI) {
        return $Default
    }

    $answer = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($answer)) {
        return $Default
    }

    return $answer
}

function Set-InfisicalAliases {
    param(
        [string]$FieldName,
        [string]$Value
    )

    switch ($FieldName) {
        'INFISICAL_APP_ID' {
            Set-OrKeepEnvValue -Key 'INFISICAL_APP_ID' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL.APP_ID' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL__APP_ID' -Value $Value
        }
        'INFISICAL_APP_SECRET' {
            Set-OrKeepEnvValue -Key 'INFISICAL_APP_SECRET' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL.APP_SECRET' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL__APP_SECRET' -Value $Value
        }
        'INFISICAL_PROJECT_ID' {
            Set-OrKeepEnvValue -Key 'INFISICAL_PROJECT_ID' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL.PROJECT_ID' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL__PROJECT_ID' -Value $Value
        }
        'INFISICAL_PROJECT_ENVIRONMENT' {
            Set-OrKeepEnvValue -Key 'INFISICAL_PROJECT_ENVIRONMENT' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL_PROJECT_ENV' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL.PROJECT_ENVIRONMENT' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL.PROJECT_ENV' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL__PROJECT_ENVIRONMENT' -Value $Value
            Set-OrKeepEnvValue -Key 'INFISICAL__PROJECT_ENV' -Value $Value
        }
    }
}

function Normalize-DottedKey {
    param([string]$Key)

    $normalized = $Key -replace '\.', '_'
    $normalized = $normalized -replace '-', '_'
    $normalized = $normalized -replace '\s+', '_'
    return $normalized.ToUpperInvariant()
}

function Write-EnvFromDottedKeys {
    param([string]$Text)

    foreach ($line in ($Text -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '^\s*#') { continue }
        if ($line -notmatch '=') { continue }

        $rawKey, $rawValue = $line.Split("=", 2)
        $normalizedKey = Normalize-DottedKey -Key $rawKey.Trim()

        switch ($normalizedKey) {
            'SECRET_KEY_BASE' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_API_KEY' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'API_SERVER_KEY' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'MCP_AUTH_TOKEN' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_BASE_URI' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_STATUS_URI' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_DASHBOARD' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_DASHBOARD_HOST' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_DASHBOARD_PORT' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_MODEL' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'HERMES_DEFAULT_PROFILE' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'VAPID_PUBLIC_KEY' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'VAPID_PRIVATE_KEY' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'BBB_SERVER' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'BBB_SECRET' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'BBB_MODERATOR_PASSWORD' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'BBB_ATTENDEE_PASSWORD' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'MEETING_PROVIDER' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_MEET_ACCESS_TOKEN' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_CLIENT_ID' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_CLIENT_SECRET' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_REFRESH_TOKEN' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_CALENDAR_ID' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
            'GOOGLE_SERVICE_ACCOUNT_KEY' { Set-OrKeepEnvValue -Key $normalizedKey -Value $rawValue.Trim() }
        }
    }
}

function Import-InfisicalSecrets {
    if (-not (Get-Command infisical -ErrorAction SilentlyContinue)) {
        return $false
    }

    $token = $env:INFISICAL_TOKEN
    if (-not $token -and $env:INFISICAL_TOKEN_FILE) {
        if (Test-Path $env:INFISICAL_TOKEN_FILE) {
            $token = (Get-Content -Path $env:INFISICAL_TOKEN_FILE -Raw).Trim()
        }
    }

    if (-not $token) {
        return $false
    }

    $args = @('export', '--format=dotenv')
    if ($env:INFISICAL_PROJECT_ID) { $args += @("--projectId=$($env:INFISICAL_PROJECT_ID)") }
    if ($env:INFISICAL_PATH) { $args += @("--path=$($env:INFISICAL_PATH)") }
    if ($env:INFISICAL_URL) { $args += @("--domain=$($env:INFISICAL_URL)") }
    $args += @("--token=$token")

    try {
        $exportText = & infisical @args 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($exportText)) {
            return $false
        }

        Write-EnvFromDottedKeys -Text $exportText
        return $true
    }
    catch {
        return $false
    }
}

function Prompt-ForSecret {
    param(
        [string]$Key,
        [string]$Label,
        [scriptblock]$GenerateBlock
    )

    if ((Get-EnvValue -Key $Key)) {
        return
    }

    while ($true) {
        $choices = if ((-not [string]::IsNullOrWhiteSpace($env:INFISICAL_TOKEN)) -or (-not [string]::IsNullOrWhiteSpace($env:INFISICAL_PROJECT_ID)) -or (Get-Command infisical -ErrorAction SilentlyContinue)) {
            "Use [I]nfisical, [M]anual value, or [G]enerate random for $Label? [I/m/g]: "
        }
        else {
            "Use [M]anual value or [G]enerate random for $Label? [m/g]: "
        }

        try {
            $choice = Read-Host $choices
        }
        catch {
            $choice = 'g'
        }

        $normalizedChoice = ($choice ?? 'g').Trim().ToLowerInvariant()

        switch ($normalizedChoice) {
            'i' {
                if (Import-InfisicalSecrets) {
                    if ((Get-EnvValue -Key $Key)) { return }
                }
                Write-Warning "Infisical did not populate $Key. Try again or choose another option."
                continue
            }
            'm' {
                try {
                    $manualValue = Read-Host "Enter $Label"
                }
                catch {
                    $manualValue = $null
                }

                if (-not [string]::IsNullOrWhiteSpace($manualValue)) {
                    Set-OrKeepEnvValue -Key $Key -Value $manualValue
                    return
                }
                continue
            }
            default {
                $value = & $GenerateBlock
                Set-OrKeepEnvValue -Key $Key -Value $value
                return
            }
        }
    }
}

function Configure-InfisicalCredentials {
    if (-not $Host.UI.RawUI) {
        return
    }

    Write-Host ''
    Write-Host 'Infisical (optional): provide app credentials for external secret resolution.'
    Write-Host 'Leave blank to keep the generated fallbacks.'

    $response = Read-Host 'Use Infisical? [y/N]'
    if ($response -notmatch '^(y|yes)$') {
        return
    }

    $appId = Read-OptionalValue -Prompt 'App ID' -Default (New-InfisicalFallbackValue -Label 'app')
    $appSecret = Read-OptionalValue -Prompt 'App Secret' -Default (New-InfisicalFallbackValue -Label 'app-secret')
    $projectId = Read-OptionalValue -Prompt 'Project ID' -Default (New-InfisicalFallbackValue -Label 'project')
    $projectEnvironment = Read-OptionalValue -Prompt 'Project environment' -Default 'dev'

    Set-InfisicalAliases -FieldName 'INFISICAL_APP_ID' -Value $appId
    Set-InfisicalAliases -FieldName 'INFISICAL_APP_SECRET' -Value $appSecret
    Set-InfisicalAliases -FieldName 'INFISICAL_PROJECT_ID' -Value $projectId
    Set-InfisicalAliases -FieldName 'INFISICAL_PROJECT_ENVIRONMENT' -Value $projectEnvironment
}

function Set-EnvValue {
    param(
        [string]$Key,
        [string]$Value
    )

    if (-not (Test-Path $EnvFile)) {
        New-Item -Path $EnvFile -ItemType File -Force | Out-Null
    }

    $lines = @()
    if (Test-Path $EnvFile) {
        $lines = Get-Content -Path $EnvFile
    }

    $existing = $lines | Where-Object { $_ -match "^$([regex]::Escape($Key))=" }
    if ($existing) {
        $updated = @()
        foreach ($line in $lines) {
            if ($line -match "^$([regex]::Escape($Key))=") {
                $updated += "$Key=$Value"
            }
            else {
                $updated += $line
            }
        }
        Set-Content -Path $EnvFile -Value $updated
        return
    }

    Add-Content -Path $EnvFile -Value "$Key=$Value"
}

function Configure-GoogleCredentials {
    if (-not $Host.UI.RawUI) {
        return
    }

    $existingToken = Get-EnvValue -Key 'GOOGLE_REFRESH_TOKEN'
    if (-not [string]::IsNullOrWhiteSpace($existingToken)) {
        return
    }

    Write-Host ''
    Write-Host 'Google Meet (optional): configure Google Meet video conferencing for All-Hands meetings.'

    $response = Read-Host 'Configure Google Meet? [y/N]'
    if ($response -notmatch '^(y|yes)$') {
        return
    }

    if ((-not [string]::IsNullOrWhiteSpace($env:INFISICAL_TOKEN)) -or (-not [string]::IsNullOrWhiteSpace($env:INFISICAL_PROJECT_ID)) -or (Get-Command infisical -ErrorAction SilentlyContinue)) {
        $useInfisical = Read-Host 'Load Google Meet credentials from Infisical? [Y/n]'
        if ($useInfisical -match '^(y|yes)$' -or [string]::IsNullOrWhiteSpace($useInfisical)) {
            $null = Import-InfisicalSecrets
            $importedToken = Get-EnvValue -Key 'GOOGLE_REFRESH_TOKEN'
            if (-not [string]::IsNullOrWhiteSpace($importedToken)) {
                Write-Host 'Google Meet credentials loaded from Infisical.'
                return
            }
            Write-Warning 'Infisical export did not find GOOGLE_REFRESH_TOKEN; proceeding to manual entry.'
        }
    }

    $clientId = Read-Host 'Google OAuth Client ID'
    if (-not [string]::IsNullOrWhiteSpace($clientId)) {
        Set-EnvValue -Key 'GOOGLE_CLIENT_ID' -Value $clientId.Trim()
    }

    $clientSecret = Read-Host 'Google OAuth Client Secret'
    if (-not [string]::IsNullOrWhiteSpace($clientSecret)) {
        Set-EnvValue -Key 'GOOGLE_CLIENT_SECRET' -Value $clientSecret.Trim()
    }

    $refreshToken = Read-Host 'Google OAuth Refresh Token'
    if (-not [string]::IsNullOrWhiteSpace($refreshToken)) {
        Set-EnvValue -Key 'GOOGLE_REFRESH_TOKEN' -Value $refreshToken.Trim()
    }

    Set-EnvValue -Key 'GOOGLE_CALENDAR_ID' -Value 'primary'
}

function Configure-BbbCredentials {
    if (-not $Host.UI.RawUI) {
        return
    }

    $existingSecret = Get-EnvValue -Key 'BBB_SECRET'
    if (-not [string]::IsNullOrWhiteSpace($existingSecret)) {
        return
    }

    Write-Host ''
    Write-Host 'BigBlueButton (optional): configure video conferencing for All-Hands meetings.'

    $response = Read-Host 'Configure BigBlueButton? [y/N]'
    if ($response -notmatch '^(y|yes)$') {
        return
    }

    if ((-not [string]::IsNullOrWhiteSpace($env:INFISICAL_TOKEN)) -or (-not [string]::IsNullOrWhiteSpace($env:INFISICAL_PROJECT_ID)) -or (Get-Command infisical -ErrorAction SilentlyContinue)) {
        $useInfisical = Read-Host 'Load BigBlueButton credentials from Infisical? [Y/n]'
        if ($useInfisical -match '^(y|yes)$' -or [string]::IsNullOrWhiteSpace($useInfisical)) {
            $null = Import-InfisicalSecrets
            $importedSecret = Get-EnvValue -Key 'BBB_SECRET'
            if (-not [string]::IsNullOrWhiteSpace($importedSecret)) {
                Write-Host 'BigBlueButton credentials loaded from Infisical.'
                return
            }
            Write-Warning 'Infisical export did not find BBB_SECRET; proceeding to manual entry.'
        }
    }

    $currentServer = Get-EnvValue -Key 'BBB_SERVER'
    if ([string]::IsNullOrWhiteSpace($currentServer)) {
        $currentServer = 'https://bigbluebutton.example.com/bigbluebutton/'
    }

    $serverUrl = Read-OptionalValue -Prompt 'BigBlueButton Server URL' -Default $currentServer
    Set-EnvValue -Key 'BBB_SERVER' -Value $serverUrl

    $secret = Read-Host 'BigBlueButton Shared Secret'
    if (-not [string]::IsNullOrWhiteSpace($secret)) {
        Set-EnvValue -Key 'BBB_SECRET' -Value $secret.Trim()
    }

    $modPw = Read-OptionalValue -Prompt 'BigBlueButton Moderator Password' -Default 'admin'
    Set-EnvValue -Key 'BBB_MODERATOR_PASSWORD' -Value $modPw

    $attPw = Read-OptionalValue -Prompt 'BigBlueButton Attendee Password' -Default 'member'
    Set-EnvValue -Key 'BBB_ATTENDEE_PASSWORD' -Value $attPw
}

if (-not (Test-Path $EnvFile)) {
    New-Item -Path $EnvFile -ItemType File -Force | Out-Null
}

$defaults = @(
    @{ Key = 'RAILS_ENV'; Value = 'production' },
    @{ Key = 'PORT'; Value = '3000' },
    @{ Key = 'HERMES_BASE_URI'; Value = 'http://hermes:8642' },
    @{ Key = 'HERMES_STATUS_URI'; Value = 'http://hermes:8642/health/detailed' },
    @{ Key = 'HERMES_DASHBOARD'; Value = 'false' },
    @{ Key = 'HERMES_DASHBOARD_HOST'; Value = '0.0.0.0' },
    @{ Key = 'HERMES_DASHBOARD_PORT'; Value = '8080' },
    @{ Key = 'HERMES_MODEL'; Value = 'hermes' },
    @{ Key = 'HERMES_DEFAULT_PROFILE'; Value = 'delegator' },
    @{ Key = 'MEETING_PROVIDER'; Value = 'auto' },
    @{ Key = 'GOOGLE_CALENDAR_ID'; Value = 'primary' },
    @{ Key = 'BBB_SERVER'; Value = 'https://bigbluebutton.example.com/bigbluebutton/' },
    @{ Key = 'BBB_SECRET'; Value = '' },
    @{ Key = 'BBB_MODERATOR_PASSWORD'; Value = 'admin' },
    @{ Key = 'BBB_ATTENDEE_PASSWORD'; Value = 'member' }
)

foreach ($entry in $defaults) {
    if (-not (Get-EnvValue -Key $entry.Key)) {
        Set-OrKeepEnvValue -Key $entry.Key -Value $entry.Value
    }
}

Configure-InfisicalCredentials
Configure-GoogleCredentials
Configure-BbbCredentials

if (-not (Get-EnvValue -Key 'SECRET_KEY_BASE')) {
    Set-OrKeepEnvValue -Key 'SECRET_KEY_BASE' -Value (New-RandomToken -Bytes 64)
}

if (-not (Get-EnvValue -Key 'HERMES_API_KEY')) {
    Prompt-ForSecret -Key 'HERMES_API_KEY' -Label 'Hermes API key' -GenerateBlock { New-HexToken -Bytes 32 }
}

if (-not (Get-EnvValue -Key 'API_SERVER_KEY')) {
    Set-OrKeepEnvValue -Key 'API_SERVER_KEY' -Value (Get-EnvValue -Key 'HERMES_API_KEY')
}

if (-not (Get-EnvValue -Key 'MCP_AUTH_TOKEN')) {
    Prompt-ForSecret -Key 'MCP_AUTH_TOKEN' -Label 'MCP auth token' -GenerateBlock { New-HexToken -Bytes 32 }
}

if (-not (Get-EnvValue -Key 'VAPID_PUBLIC_KEY') -or -not (Get-EnvValue -Key 'VAPID_PRIVATE_KEY')) {
    if (-not (Get-Command ruby -ErrorAction SilentlyContinue)) {
        throw "Ruby is required to generate VAPID keys. Install Ruby and rerun this installer."
    }

    $vapIdOutput = & ruby (Join-Path $ScriptDir 'script/admin/create-vapid-key') 2>$null
    $publicKey = $null
    $privateKey = $null

    foreach ($line in $vapIdOutput) {
        if ($line -match '^PUBLIC KEY\s*:\s*(.+)$') {
            $publicKey = $matches[1].Trim()
        }
        elseif ($line -match '^PRIVATE KEY\s*:\s*(.+)$') {
            $privateKey = $matches[1].Trim()
        }
    }

    if (-not $publicKey -or -not $privateKey) {
        throw "Unable to generate VAPID keys from the Ruby helper script."
    }

    Set-OrKeepEnvValue -Key 'VAPID_PUBLIC_KEY' -Value $publicKey
    Set-OrKeepEnvValue -Key 'VAPID_PRIVATE_KEY' -Value $privateKey
}

function Write-ProviderSummary {
    $googleTok = Get-EnvValue -Key 'GOOGLE_REFRESH_TOKEN'
    if (-not $googleTok) { $googleTok = Get-EnvValue -Key 'GOOGLE_MEET_ACCESS_TOKEN' }
    $bbbSec = Get-EnvValue -Key 'BBB_SECRET'
    $bbbServer = Get-EnvValue -Key 'BBB_SERVER'

    if ($googleTok) {
        Write-Host "Meeting Provider: Google Meet (active)"
    } elseif ($bbbSec) {
        Write-Host "Meeting Provider: BigBlueButton (active: $bbbServer)"
    } else {
        Write-Host "Meeting Provider: None (All-Hands disabled)"
    }
}

if ($DryRun) {
    Write-Host "Dry run only; Docker Compose was not started."
    Write-Host "Env file: $EnvFile"
    Write-Host "Compose file: $ComposeFile"
    Write-ProviderSummary
    return
}

Write-Host "Starting Docker Compose with generated environment..."
& docker compose -f $ComposeFile up --build -d

Write-Host "Env file: $EnvFile"
Write-Host "App URL: http://localhost:3000"
Write-Host "Hermes dashboard: http://localhost:8080"
Write-ProviderSummary
