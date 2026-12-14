param(
    [string] $Kotlinc = 'kotlinc',
    [string] $Java = 'java'
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..\..')).Path
$publication = Join-Path $repository 'app\android\app\src\main\kotlin\com\pulsys\app\ReportCopyPublication.kt'
$test = Join-Path $PSScriptRoot 'ReportCopyPublicationTest.kt'
$fixtureJar = Join-Path ([System.IO.Path]::GetTempPath()) "PulsysReportCopy-$([Guid]::NewGuid()).jar"
try {
    & $Kotlinc -Werror -jvm-target 17 -include-runtime -d $fixtureJar $publication $test
    if ($LASTEXITCODE -ne 0) { throw "Kotlin fixture compilation failed ($LASTEXITCODE)" }
    & $Java -jar $fixtureJar
    if ($LASTEXITCODE -ne 0) { throw "Report publication fixture failed ($LASTEXITCODE)" }
} finally {
    if (Test-Path -LiteralPath $fixtureJar) {
        Remove-Item -LiteralPath $fixtureJar
    }
}
