param([string] $File = (Join-Path $PSScriptRoot 'paired.json'))
$ErrorActionPreference = 'Stop'
$records = Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($scenario in @('playing','paused','empty')) {
    foreach ($version in @('base','live')) {
        $rows = @($records | Where-Object { $_.scenario -eq $scenario -and $_.ver -eq $version })
        $samples = @($rows | ForEach-Object { $_.samples } | Sort-Object)
        if ($rows.Count -ne 5 -or $samples.Count -ne 200) { throw "incomplete $scenario/$version" }
        $index50 = [math]::Ceiling(0.5 * $samples.Count) - 1
        $index90 = [math]::Ceiling(0.9 * $samples.Count) - 1
        [PSCustomObject]@{
            Scenario=$scenario
            Version=$version
            Samples=$samples.Count
            P50ms=$samples[$index50]/1000
            P90ms=$samples[$index90]/1000
            Builds10=(@($rows | ForEach-Object {[int]$_.builds.all} | Sort-Object -Unique) -join ',')
            Panel10=(@($rows | ForEach-Object {[int]$_.builds.panel} | Sort-Object -Unique) -join ',')
            Time10=(@($rows | ForEach-Object {[int]$_.builds.fushi_audiobook_time} | Sort-Object -Unique) -join ',')
            ChapterReads10=(@($rows | ForEach-Object {[int]$_.timelineReads} | Sort-Object -Unique) -join ',')
        }
    }
}
