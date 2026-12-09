param([Parameter(Mandatory)][string]$VerifiedZip)
$ErrorActionPreference = 'Stop'
$root = 'C:\wxpair'
$normal = "$root\normal"
$plain = "$root\plain"
$image = "$root\pdl"
$out = "$root\out"
$recipient = "$root\Fresh Strawberry Perl"
$null = New-Item -ItemType Directory -Path $normal,$plain,$image,$out,$recipient
$zip = "$env:ProgramFiles\7-Zip\7z.exe"
function Run([string]$Program,[string[]]$Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed ($LASTEXITCODE): $Arguments" }
}
function Fetch([string]$Name,[string]$Digest,[string]$Destination) {
    $file = Join-Path $root $Name
    $upstream = 'https://github.com/StrawberryPerl/Perl-Dist-Strawberry/releases/download/SP_54231_64bit'
    Run curl.exe @('--fail','--location','--silent','--show-error','--retry','3','--output',$file,"$upstream/$Name")
    if ((Get-FileHash $file).Hash -ine $Digest) { throw "Incorrect digest for $Name" }
    Run $zip @('x','-y',"-o$Destination",$file)
    Remove-Item -LiteralPath $file
}
Run $zip @('x','-y',"-o$normal",$VerifiedZip)
Fetch 'strawberry-perl-5.42.3.1-64bit-portable.zip' '6a081a811781c30aca51dbc036afd93092af91e3297901f02c17043795a10690' $plain
Fetch 'strawberry-perl-5.42.3.1-64bit-PDL.zip' 'a182372ce3d49b30d8a705082fe0359a14e1756ac463d57c85ce258c9021a2ef' $image

# Apply the files changed by the verified build relative to its clean upstream base.
$count = 0
foreach ($subdir in 'perl\site','licenses\wxWidgets') {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $normal $subdir) -Recurse -File) {
        $relative = [IO.Path]::GetRelativePath($normal,$file.FullName)
        $original = Join-Path $plain $relative
        if ((Test-Path -LiteralPath $original) -and (Get-Item -LiteralPath $original).Length -eq $file.Length) {
            if ((Get-FileHash -LiteralPath $original).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
        }
        $destination = Join-Path $image $relative
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force
        Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
        $count++
    }
}
if ($count -le 0) { throw 'The verified Wx ZIP supplied no site files.' }
Write-Host "Installed $count changed site and notice files in the official PDL ZIP."
Copy-Item -LiteralPath "$PSScriptRoot\smoke.pl" -Destination "$image\verify-wx.pl"
@(
    'Community build based on Strawberry Perl 5.42.3.1 x64 UCRT (PDL).'
    'Extract and run portableshell.bat to open its Perl shell.'
    'To verify: portableshell.bat verify-wx.pl wx-pdl'
    'Includes Alien::wxWidgets 0.73, wxWidgets 3.2.8 and Wx 3.011.'
    'Build recipe: https://github.com/oodler577/Perl-Dist-Strawberry/wiki/Portable-wxPerl-build-and-release'
) | Set-Content -LiteralPath "$image\README-wx.txt" -Encoding utf8

$env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
foreach ($name in 'PERL5LIB','PERLLIB','PERL5OPT','WXDIR','WXWIN','WX_CONFIG') {
    [Environment]::SetEnvironmentVariable($name,$null)
}
function Verify([string]$Directory,[string]$Edition) {
    $stdout = Join-Path $out "$Edition-validation.txt"
    $stderr = Join-Path $root "$Edition-validation.err"
    $process = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -WorkingDirectory $Directory -ArgumentList '/d','/c','portableshell.bat','verify-wx.pl',$Edition -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru
    if (!$process.WaitForExit(90000)) {
        & "$env:SystemRoot\System32\taskkill.exe" /PID $process.Id /T /F
        Get-Content $stdout,$stderr
        throw "$Edition smoke test timed out"
    }
    Get-Content $stdout,$stderr
    if ($process.ExitCode -ne 0) { throw "$Edition smoke test failed with code $($process.ExitCode)" }
    if (!(Select-String -LiteralPath $stdout -SimpleMatch "Portable $Edition GUI test passed." -Quiet)) { throw "$Edition smoke test did not record success" }
}
Verify $normal 'wx'
Verify $image 'wx-pdl'
$target = "$out\strawberry-perl-5.42.3.1-64bit-wx-pdl-portable.zip"
Push-Location $image
try { Run $zip @('a','-tzip','-mx=3',$target,'*') } finally { Pop-Location }
Move-Item -LiteralPath $image -Destination "$root\built-image"
Move-Item -LiteralPath $normal -Destination "$root\verified-image"
Run $zip @('t',$target)
Run $zip @('x','-y',"-o$recipient",$target)
Verify $recipient 'wx-pdl'
Copy-Item -LiteralPath $VerifiedZip -Destination $out
