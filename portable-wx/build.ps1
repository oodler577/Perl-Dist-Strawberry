param(
    [Parameter(Mandatory)] [ValidateSet('wx','wx-pdl')] [string] $Edition,
    [Parameter(Mandatory)] [string] $WorkRoot,
    [Parameter(Mandatory)] [string] $OutputDirectory
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
function Run([string] $Program, [string[]] $Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed ($LASTEXITCODE) running $Arguments" }
}
function Fetch([string] $Url, [string] $Hash) {
    $file = Join-Path $WorkRoot ([IO.Path]::GetFileName(([uri]$Url).AbsolutePath))
    Run $curl @('--fail','--location','--silent','--show-error','--retry','4','--output',$file,$Url)
    if ((Get-FileHash -LiteralPath $file).Hash -ine $Hash) { throw "SHA-256 mismatch for $Url" }
    $file
}

$version = '5.42.3.1'
$isPdl = $Edition -eq 'wx-pdl'
$base = if ($isPdl) { 'PDL' } else { 'portable' }
$baseHash = if ($isPdl) {
    'a182372ce3d49b30d8a705082fe0359a14e1756ac463d57c85ce258c9021a2ef'
} else {
    '6a081a811781c30aca51dbc036afd93092af91e3297901f02c17043795a10690'
}
if (Test-Path $WorkRoot) { throw "Choose a fresh work root: $WorkRoot already exists" }
$image = Join-Path $WorkRoot 'image'
$null = New-Item -ItemType Directory -Path $image, $OutputDirectory -Force
$systemPath = "$env:SystemRoot\System32;$env:SystemRoot"
$zip = "$env:ProgramFiles\7-Zip\7z.exe"
$curl = "$env:SystemRoot\System32\curl.exe"
$tar = "$env:SystemRoot\System32\tar.exe"
$archive = Fetch "https://github.com/StrawberryPerl/Perl-Dist-Strawberry/releases/download/SP_54231_64bit/strawberry-perl-$version-64bit-$base.zip" $baseHash
Run $zip @('x','-y',"-o$image",$archive)
Remove-Item -LiteralPath $archive
foreach ($name in 'PERL5LIB','PERLLIB','PERL5OPT','PERL_LOCAL_LIB_ROOT','PERL_MM_OPT','PERL_MB_OPT','MAKEFLAGS','WXDIR','WXWIN','WX_CONFIG') {
    [Environment]::SetEnvironmentVariable($name, $null)
}
$env:Path = "$image\perl\site\bin;$image\perl\bin;$image\c\bin;$systemPath"
$perl = "$image\perl\bin\perl.exe"
$make = "$image\c\bin\gmake.exe"
Run $perl @('-V:version','-V:archname','-V:cc')
Run "$image\c\bin\gcc.exe" @('--version')

$modules = @(
    @{
        name = 'Module-Pluggable-6.4'
        url = 'https://cpan.metacpan.org/authors/id/S/SI/SIMONW/Module-Pluggable-6.4.tar.gz'
        hash = '970fd13accd3d538e637db080ebbd9898020c8b5591837c8493a39edd737922d'
    },
    @{
        name = 'ExtUtils-XSpp-0.19'
        url = 'https://cpan.metacpan.org/authors/id/M/MB/MBARBON/ExtUtils-XSpp-0.19.tar.gz'
        hash = '00a7372695fc10f9f3a2fe3343ab758f3887ca35865520c2a2eb67b360c03d34'
    },
    @{
        name = 'Alien-wxWidgets-0.73'
        url = 'https://github.com/sciurius/perl-Alien-wxWidgets/releases/download/R0.73/Alien-wxWidgets-0.73.tar.gz'
        hash = '4f230858ad7010c05f6bf9e111f686fe7ccc027be9826e9588a68640c3bd4872'
    },
    @{
        name = 'Wx-3.011'
        url = 'https://github.com/sciurius/wxPerl/releases/download/R3.011/Wx-3.011.tar.gz'
        hash = '70f54bdd3d5a67b1fe707631a5f1c147db7a8a53528e5ddb80591603f772777a'
    }
)
foreach ($module in $modules) {
    $archive = Fetch $module.url $module.hash
    Run $tar @('-xzf',$archive,'-C',$WorkRoot)
    Push-Location (Join-Path $WorkRoot $module.name)
    try {
        switch ($module.name) {
            'ExtUtils-XSpp-0.19' {
                Run $perl @('Build.PL')
                Run $perl @('Build')
                # Wx exercises the generated bindings in its build and test suite.
                Run $perl @('Build','install')
            }
            'Alien-wxWidgets-0.73' {
                $wx = Fetch 'https://github.com/wxWidgets/wxWidgets/releases/download/v3.2.8/wxWidgets-3.2.8.tar.bz2' 'c74784904109d7229e6894c85cfa068f1106a4a07c144afd78af41f373ee0fe6'
                $notices = "$image\licenses\wxWidgets"
                $null = New-Item -ItemType Directory -Path $notices -Force
                Run $zip @('e','-y',"-o$WorkRoot",$wx)
                $wxTar = Join-Path $WorkRoot 'wxWidgets-3.2.8.tar'
                try {
                    Run $tar @('-xf',$wxTar,'-C',$notices,'--strip-components','2',
                        'wxWidgets-3.2.8/docs/licence.txt','wxWidgets-3.2.8/docs/lgpl.txt','wxWidgets-3.2.8/docs/gpl.txt')
                } finally {
                    Remove-Item -LiteralPath $wxTar
                }
                Copy-Item -LiteralPath $wx -Destination .
                Run $perl @('Build.PL','--wxWidgets-build','--wxWidgets-version=3.2.8','--wxWidgets-source=tar.bz2','--wxWidgets-build-opengl','--wxWidgets-portable')
                Run $perl @('Build')
                Run $perl @('Build','test')
                Run $perl @('Build','install')
            }
            default {
                Run $perl @('Makefile.PL')
                Run $make @()
                Run $make @('test')
                Run $make @('install')
            }
        }
    } finally {
        Pop-Location
    }
}
Copy-Item -LiteralPath "$PSScriptRoot\smoke.pl" -Destination "$image\verify-wx.pl"
@(
    "Community build based on Strawberry Perl $version x64 UCRT ($base)."
    'Extract the ZIP and run portableshell.bat to open its Perl shell.'
    "To verify: portableshell.bat verify-wx.pl $Edition"
    'Includes Alien::wxWidgets 0.73, wxWidgets 3.2.8 and Wx 3.011.'
    'Build recipe: https://github.com/oodler577/Perl-Dist-Strawberry/wiki/Portable-wxPerl-build-and-release'
) | Set-Content -LiteralPath "$image\README-wx.txt" -Encoding utf8
$output = Join-Path $OutputDirectory "strawberry-perl-$version-64bit-$Edition-portable.zip"
Push-Location $image
try { Run $zip @('a','-tzip','-mx=3',$output,'*') } finally { Pop-Location }
Move-Item -LiteralPath $image -Destination (Join-Path $WorkRoot 'built-image')
$env:Path = $systemPath
$recipient = Join-Path $WorkRoot 'Fresh Strawberry Perl'
$null = New-Item -ItemType Directory -Path $recipient
Run $zip @('t',$output)
Run $zip @('x','-y',"-o$recipient",$output)
Push-Location $recipient
try {
    Run '.\portableshell.bat' @('verify-wx.pl',$Edition) |
        Tee-Object -FilePath (Join-Path $OutputDirectory "$Edition-validation.txt")
} finally { Pop-Location }
Get-FileHash -LiteralPath $output
