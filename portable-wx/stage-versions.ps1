param([Parameter(Mandatory)][string] $OutputDirectory)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$archiveTool = "$env:ProgramFiles\7-Zip\7z.exe"
$prefix = 'strawberry-perl-5.42.3.1-64bit'
$first = 'https://github.com/oodler577/Perl-Dist-Strawberry/releases/download/community-wx-5.42.3.1-1'
$originalHashes = @{
    'wx' = 'c1180a8fc6967bca9b3664b03408872376c0617101c49f14fb878ab1b3db9b2f'
    'wx-pdl' = '445949d3bade266d8b6213b87686011cb84fede33624ae4005c7ed20153ffe52'
}
$null = New-Item -ItemType Directory -Path $OutputDirectory
foreach ($version in '3.010', '3.011') {
    foreach ($edition in 'wx', 'wx-pdl') {
        $variant = if ($edition -eq 'wx-pdl') { '-pdl' } else { '' }
        $source = "$prefix-$edition-portable.zip"
        $target = Join-Path $OutputDirectory "$prefix-wx-$version$variant-portable.zip"
        if ($version -eq '3.010') {
            & curl.exe --fail --location --silent --show-error --retry 4 -o $target "$first/$source"
            if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $target).Hash -ine $originalHashes[$edition]) {
                throw "Could not verify the original $edition ZIP"
            }
            & $archiveTool d -tzip $target README-wx.txt verify-wx.pl
            if ($LASTEXITCODE -ne 0) { throw "Could not remove the two fork-only files from $target" }
        } else {
            Copy-Item -LiteralPath "C:\wxpair\out\$source" -Destination $target
        }

        $recipient = "C:\wx-distribution\Fresh Strawberry $version $edition"
        & $archiveTool t $target
        if ($LASTEXITCODE -ne 0) { throw "Invalid ZIP $target" }
        & $archiveTool x -y "-o$recipient" $target
        if ($LASTEXITCODE -ne 0) { throw "Could not extract $target" }
        foreach ($name in 'README.txt','portable.perl','portableshell.bat','perl','c','data') {
            if (!(Test-Path -LiteralPath (Join-Path $recipient $name))) { throw "Missing upstream path $name" }
        }
        foreach ($name in 'README-wx.txt', 'verify-wx.pl') {
            if (Test-Path -LiteralPath (Join-Path $recipient $name)) { throw "Unexpected fork-only path $name" }
        }

        $log = Join-Path $OutputDirectory "$version-$edition-validation.txt"
        $err = Join-Path $OutputDirectory "$version-$edition-validation.err"
        $arguments = '/d','/c','portableshell.bat',('"{0}\smoke.pl"' -f $PSScriptRoot),$edition,$version
        $env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
        $proc = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -WorkingDirectory $recipient -ArgumentList $arguments -RedirectStandardOutput $log -RedirectStandardError $err -PassThru
        if (!$proc.WaitForExit(90000)) {
            & "$env:SystemRoot\System32\taskkill.exe" /PID $proc.Id /T /F
            Get-Content $log,$err
            throw "$version $edition verification timed out"
        }
        Get-Content $log,$err
        if ($proc.ExitCode -ne 0) { throw "$version $edition failed verification ($($proc.ExitCode))" }
        if (!(Select-String -LiteralPath $log -SimpleMatch "Portable $edition GUI test passed." -Quiet)) {
            throw "$version $edition did not record success"
        }
    }
}
