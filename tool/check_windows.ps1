# Starts the built app on Windows, and checks that it opens its window and stays open.
# Run it after "flutter build windows".
$ErrorActionPreference = 'Stop'
$program = Join-Path $PSScriptRoot '..\build\windows\x64\runner\Release\frontend.exe'
$app = Start-Process $program -PassThru
try {
    $end = (Get-Date).AddSeconds(60)
    do {
        Start-Sleep 1
        $app.Refresh()
        if ($app.HasExited) { throw "It stopped by itself with code $($app.ExitCode)" }
    } until ($app.MainWindowHandle -ne 0 -or (Get-Date) -gt $end)
    if ($app.MainWindowHandle -eq 0) { throw "It didn't open a window" }
    # Long enough to crash if a file is missing
    Start-Sleep 10
    $app.Refresh()
    if ($app.HasExited) { throw "It stopped by itself with code $($app.ExitCode)" }
    if (-not $app.Responding) { throw "It doesn't respond" }
    Write-Host 'It works'
}
finally {
    if (-not $app.HasExited) { $app.Kill() }
}
