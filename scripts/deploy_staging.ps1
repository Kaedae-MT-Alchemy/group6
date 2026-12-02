# Safe Staging Deployment Script (MT Alchemy / Alchemy360)
# Usage (Dry Run by default):
#   .\scripts\deploy_staging.ps1
# Usage (Remote Execution - requires explicit confirmation):
#   .\scripts\deploy_staging.ps1 -Execute

[CmdletBinding()]
param(
  [switch]$Execute,
  [string]$ConfigPath = "config/staging.json",
  [string]$ProdConfigPath = "config/prod.json"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Migrations = @(
  "supabase/migrations/0001_init.sql",
  "supabase/migrations/0002_hardening_and_features.sql",
  "supabase/migrations/0003_staging_security_and_ai.sql",
  "supabase/migrations/0004_phase5_security_hardening.sql",
  "supabase/migrations/0005_rpc_privilege_hardening.sql"
)

$EdgeFunctions = @(
  @{ Name = "signed-download"; Flags = @() },
  @{ Name = "create-payment-checkout"; Flags = @() },
  @{ Name = "payment-webhook"; Flags = @("--no-verify-jwt") },
  @{ Name = "send-email"; Flags = @() },
  @{ Name = "ai-assistant"; Flags = @() }
)

$RequiredSecrets = @(
  "SUPABASE_SERVICE_ROLE_KEY",
  "PAYMENT_WEBHOOK_SECRET",
  "BILLPLZ_API_KEY",
  "BILLPLZ_COLLECTION_ID",
  "BILLPLZ_X_SIGNATURE_KEY",
  "BILLPLZ_SANDBOX",
  "RESEND_API_KEY",
  "EMAIL_WORKER_SECRET",
  "EMAIL_FROM",
  "AI_API_KEY",
  "AI_PROVIDER",
  "AI_MODEL"
)

function Resolve-SupabaseRunner {
  if (Get-Command supabase -ErrorAction SilentlyContinue) {
    return "supabase"
  }
  if (Get-Command npx -ErrorAction SilentlyContinue) {
    return "npx"
  }
  throw "Neither 'supabase' CLI nor 'npx' was found on PATH."
}

function Invoke-Supabase([string[]]$CliArgs) {
  $runner = Resolve-SupabaseRunner
  if ($runner -eq "supabase") {
    & supabase @CliArgs
  } else {
    & npx --yes supabase @CliArgs
  }
  if ($LASTEXITCODE -ne 0) {
    throw "Supabase CLI command failed ($LASTEXITCODE): $($CliArgs -join ' ')"
  }
}

if (-not (Test-Path $ConfigPath)) {
  throw "Missing $ConfigPath. Copy config/staging.env.example.json to $ConfigPath and populate staging values first."
}

$staging = Get-Content -Raw $ConfigPath | ConvertFrom-Json
if ("$($staging.APP_ENV)".Trim().ToLower() -ne "staging") {
  throw "Refusing to run: APP_ENV in $ConfigPath must be 'staging' (found '$($staging.APP_ENV)')."
}
if ($staging.PAYMENT_SANDBOX -ne $true) {
  throw "Refusing to run: PAYMENT_SANDBOX in staging must be true."
}

$url = "$($staging.SUPABASE_URL)".Trim()
if ($url -match "YOUR_STAGING_PROJECT|YOUR_PROJECT|YOUR_PROD_PROJECT|<") {
  throw "SUPABASE_URL in $ConfigPath still contains a template placeholder."
}
if ($url -notmatch "^https://([a-z0-9-]+)\.supabase\.co/?$") {
  throw "SUPABASE_URL does not match expected https://<project-ref>.supabase.co format."
}
$projectRef = $Matches[1]

if (Test-Path $ProdConfigPath) {
  $prod = Get-Content -Raw $ProdConfigPath | ConvertFrom-Json
  if ("$($prod.SUPABASE_URL)".Trim().ToLower() -eq $url.ToLower()) {
    throw "SAFETY ABORT: Staging SUPABASE_URL matches $ProdConfigPath SUPABASE_URL. Never target production!"
  }
}

$cliRunner = Resolve-SupabaseRunner
New-Item -ItemType Directory -Force -Path "logs" | Out-Null
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logPath = "logs/staging_deploy_$timestamp.log"

function Write-Log([string]$Message) {
  $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
  Write-Host $line
  Add-Content -Path $logPath -Value $line
}

Write-Log "=== Alchemy360 Staging Deployment Plan ==="
Write-Log "Target Environment : $($staging.APP_ENV)"
Write-Log "Supabase Ref       : $projectRef"
Write-Log "CLI Runner         : $cliRunner"
Write-Log "Execution Mode     : $(if ($Execute) { 'LIVE REMOTE' } else { 'DRY RUN (no remote changes)' })"
Write-Log "Migrations queued:"
foreach ($m in $Migrations) {
  if (-not (Test-Path $m)) { throw "Missing migration file: $m" }
  Write-Log "  - $m"
}
Write-Log "Edge Functions queued:"
foreach ($fn in $EdgeFunctions) {
  $fnPath = "supabase/functions/$($fn.Name)/index.ts"
  if (-not (Test-Path $fnPath)) { throw "Missing Edge Function: $fnPath" }
  Write-Log "  - $($fn.Name) $($fn.Flags -join ' ')"
}
Write-Log "Required server secret names (values checked silently, never printed):"
foreach ($secretName in $RequiredSecrets) {
  $present = -not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($secretName))
  Write-Log ("  - {0}: {1}" -f $secretName, $(if ($present) { "env set" } else { "not in local shell env (must exist in Supabase project secrets)" }))
}

if (-not $Execute) {
  Write-Log "Dry run complete. Re-run with -Execute after human approval to deploy."
  exit 0
}

$confirmPrompt = "DEPLOY STAGING $projectRef"
Write-Host ""
Write-Host "Type exact confirmation phrase to proceed: $confirmPrompt" -ForegroundColor Yellow
$typed = Read-Host "Confirmation"
if ($typed -ne $confirmPrompt) {
  Write-Log "Aborted: confirmation phrase did not match."
  exit 1
}

try {
  Write-Log "Linking Supabase project $projectRef..."
  Invoke-Supabase @("link", "--project-ref", $projectRef)

  Write-Log "Applying database migrations via supabase db push..."
  Invoke-Supabase @("db", "push")

  foreach ($fn in $EdgeFunctions) {
    Write-Log "Deploying Edge Function: $($fn.Name)..."
    $deployArgs = @("functions", "deploy", $fn.Name) + @($fn.Flags)
    Invoke-Supabase $deployArgs
  }

  Write-Log "Staging deployment finished successfully."
} catch {
  Write-Log "ERROR: $($_.Exception.Message)"
  exit 1
}
