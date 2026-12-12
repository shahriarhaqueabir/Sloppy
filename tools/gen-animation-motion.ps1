# Generates animationmotion.md: every trick and orb pattern with its code.
# Usage: pwsh -File tools/gen-animation-motion.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$motion = Get-Content (Join-Path $repo 'src/Slop.Motion.ps1')
$face = Get-Content (Join-Path $repo 'src/Slop.Face.ps1')

function Find-LineIdx([object[]]$Lines, [scriptblock]$Pred, [int]$From = 0) {
    for ($i = $From; $i -lt $Lines.Count; $i++) { if (& $Pred $Lines[$i]) { return $i } }
    return -1
}

function Get-Cases([object[]]$Lines, [int]$Start, [int]$End, [int]$Indent) {
    $pad = ' ' * $Indent
    $out = @{}
    $cur = $null
    for ($i = $Start; $i -lt $End; $i++) {
        $m = [regex]::Match($Lines[$i], '^' + $pad + "(?:'([a-z0-9-]+)'|(default)) \{")
        if ($m.Success) {
            $cur = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { '__default__' }
            $out[$cur] = [Collections.Generic.List[string]]::new()
            $out[$cur].Add($Lines[$i])
            continue
        }
        if ($null -ne $cur) { $out[$cur].Add($Lines[$i]) }
    }
    return $out
}

# Trick switch: stop at its own closing brace. Reaching for the next landmark
# made the last case swallow whatever followed the switch (the hop timeline),
# and every added case silently re-attributed that block.
$tStart = Find-LineIdx $motion { param($l) $l -match '^\s*switch \(\$State\.Trick\) \{' }
$tEnd = Find-LineIdx $motion { param($l) $l -match '^ {8}\}$' } ($tStart + 1)
if ($tEnd -lt 0) { throw 'trick switch close not found' }
$trickCases = Get-Cases $motion ($tStart + 1) $tEnd 12

# Trick names, durations and doc order all come from the duration table, in
# source order. The previous hand-kept name list drifted every time a trick was
# added (the new trick silently vanished) and durations were never parsed at all.
$durations = [ordered]@{}
$inDur = $false
foreach ($l in $motion) {
    if ($l -match '^\$script:SlopTrickDurations') { $inDur = $true; continue }
    if ($inDur -and $l.Trim() -eq '}') { break }
    if (-not $inDur) { continue }
    foreach ($m in [regex]::Matches($l, "(?:'([a-z0-9-]+)'|([a-z0-9-]+))\s*=\s*([0-9.]+)")) {
        $name = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
        $durations[$name] = $m.Groups[3].Value
    }
}
$trickOrder = @($durations.Keys)
if ($trickOrder.Count -eq 0) { throw 'no tricks found in the duration table' }

$invoke = Find-LineIdx $motion { param($l) $l -match '^function Invoke-SlopTrick' }
$stStart = Find-LineIdx $motion { param($l) $l -match '^\s*switch \(\$Trick\) \{' } $invoke
$stEnd = Find-LineIdx $motion { param($l) $l -match '^    \}' } ($stStart + 1)
$startCases = Get-Cases $motion ($stStart + 1) $stEnd 8

$orb = @{}
$inTable = $false
foreach ($l in $motion) {
    if ($l -match '\$script:SlopTrickOrbPhases') { $inTable = $true; continue }
    if ($inTable -and $l.Trim() -eq '}') { break }
    if (-not $inTable) { continue }
    $m = [regex]::Match($l, "^\s*'([a-z0-9-]+)'\s*=\s*(.+)$")
    if (-not $m.Success) { continue }
    $orb[$m.Groups[1].Value] = @([regex]::Matches($m.Groups[2].Value, "Until = ([0-9.]+); Pattern = '([a-z0-9-]+)'; Speed = ([0-9.]+)") | ForEach-Object {
        @{ Until = [double]$_.Groups[1].Value; Pattern = $_.Groups[2].Value; Speed = $_.Groups[3].Value }
    })
}

function Format-OrbPhases([object[]]$Phases) {
    if (-not $Phases -or $Phases.Count -eq 0) { return '-' }
    $parts = @()
    $from = 0.0
    foreach ($p in $Phases) {
        $to = if ($p.Until -ge 99) { 'end' } else { $p.Until.ToString('0.00') + 's' }
        $parts += ('`{0}` {1:0.00}-{2} (speed {3})' -f $p.Pattern, $from, $to, $p.Speed)
        $from = $p.Until
    }
    return ($parts -join ' -> ')
}

$aliases = @{}
foreach ($l in $motion) {
    $m = [regex]::Match($l, "^\s*'([a-z ]+)'\s*\{\s*return '([a-z0-9-]+)'\s*\}")
    if ($m.Success) { $aliases[$m.Groups[1].Value] = $m.Groups[2].Value }
}
$aliasTo = @{}
foreach ($k in $aliases.Keys) {
    $target = $aliases[$k]
    if (-not $aliasTo.ContainsKey($target)) { $aliasTo[$target] = @() }
    $aliasTo[$target] += $k
}
$aliasLine = (@($aliasTo.Keys | Sort-Object | ForEach-Object {
    (($aliasTo[$_] | Sort-Object | ForEach-Object { '/' + $_ }) -join ', ') + ' -> /' + $_
})) -join ' · '

$fStart = Find-LineIdx $face { param($l) $l -match '^\s*switch \(\$Pattern\) \{' }
$fEnd = Find-LineIdx $face { param($l) $l -match '^        \}' } ($fStart + 1)
$faceCases = Get-Cases $face ($fStart + 1) $fEnd 12

# the placement branch is the 8-space `if ($drawOn)` whose body mentions $maxR
$drawCode = @()
for ($i = 0; $i -lt $face.Count; $i++) {
    if ($face[$i] -match '^        if \(\$drawOn\) \{') {
        if (($face[$i..([Math]::Min($i + 12, $face.Count - 1))] -join "`n") -match '\$maxR') {
            $e = $i + 1
            while ($e -lt $face.Count -and $face[$e] -notmatch '^        \}') { $e++ }
            $drawCode = @($face[$i..$e])
            break
        }
    }
}

$spiro = @{}
foreach ($l in $face) {
    $m = [regex]::Match($l, "^\s*'(spiro-[a-z]+)'\s*=\s*(\@\{.+\})$")
    if ($m.Success) { $spiro[$m.Groups[1].Value] = $m.Groups[2].Value }
}
$paletteLines = @()
$inPal = $false
foreach ($l in $face) {
    if ($l -match '\$script:FacePalette = @\{') { $inPal = $true; continue }
    if ($inPal -and $l.Trim() -eq '}') { break }
    if ($inPal) { $paletteLines += $l }
}

$patternOrder = @('scattered','ring','cluster','line','spiral','wave','orbit','pulse','double-ring','grid','cross','star','heart','figure8','vortex','random-walk','breath','zigzag','flower','helix','diamond','triangle','crescent','burst','smile','spiro-calm','spiro-orbit','spiro-tight','spiro-draw','spiro-helix','spiro-rose','spiro-fade','spiro-shard','spiro-bloom','spiro-heavy','spiro-fever','spiro-contract','spiro-scan')

$doc = [Collections.Generic.List[string]]::new()
$doc.Add('# Animation and motion - every trick and orb pattern')
$doc.Add('')
$doc.Add('Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + '. Regenerate with `pwsh -File tools/gen-animation-motion.ps1`.')
$doc.Add('')
$doc.Add('Resolution order in `$script:SlopSendAction` (`src/Slop.ps1`): tricks first (`Resolve-SlopTrickCommand`), then orb patterns (`Resolve-SlopOrbCommand`: one command per pattern plus `/orb <pattern>`), then feel states (`Resolve-SlopFeelCommand`). Because tricks win, `/wave` is the trick; the orb is `/orb wave`.')
$doc.Add('')
$doc.Add('## Tricks')
$doc.Add('')
$doc.Add('| Command | Duration | Orb phases (pattern: time range, speed) |')
$doc.Add('|---|---:|---|')
foreach ($name in $trickOrder) {
    $doc.Add(('| `/{0}` | {1}s | {2} |' -f $name, $durations[$name], (Format-OrbPhases $orb[$name])))
}
$doc.Add('')
$doc.Add('**Aliases:** ' + $aliasLine)
$doc.Add('')
$doc.Add('**Retired:** `/dizzy`, `/excited` (go to the model as chat).')
foreach ($name in $trickOrder) {
    $doc.Add('')
    $doc.Add(('### `/{0}` - {1}s' -f $name, $durations[$name]))
    $doc.Add('Orbs: ' + (Format-OrbPhases $orb[$name]))
    $doc.Add('')
    if ($trickCases.ContainsKey($name)) {
        $doc.Add('Sloppy timeline (`Update-SlopTrickState`):')
        $doc.Add('```powershell')
        foreach ($l in $trickCases[$name]) { $doc.Add($l) }
        $doc.Add('```')
    } else {
        $doc.Add('_No Sloppy-timeline branch: the hop phase machine owns this trick._')
    }
    if ($startCases.ContainsKey($name)) {
        $doc.Add('Start state (`Invoke-SlopTrick`):')
        $doc.Add('```powershell')
        foreach ($l in $startCases[$name]) { $doc.Add($l) }
        $doc.Add('```')
    } else {
        $doc.Add('_No start-state branch: begins from the current pose._')
    }
}

$doc.Add('')
$doc.Add('## Orb patterns')
$doc.Add('')
$doc.Add('Renderer: `Update-SlopFaceLayer` in `src/Slop.Face.ps1` (32 dots, positions normalized to the face region, blended over the active transition profile). `scattered` is the `default` branch.')
$doc.Add('')
foreach ($name in $patternOrder) {
    $doc.Add('')
    $doc.Add(('### `{0}`' -f $name))
    $key = if ($name -eq 'scattered') { '__default__' } else { $name }
    if ($spiro.ContainsKey($name)) {
        $doc.Add('Rosette parameters: `' + $name + ' = ' + $spiro[$name] + '`')
        $doc.Add('')
        $doc.Add('Placement comes from the shared rosette renderer (below).')
    }
    if ($faceCases.ContainsKey($key)) {
        $doc.Add('```powershell')
        foreach ($l in $faceCases[$key]) { $doc.Add($l) }
        $doc.Add('```')
    }
}
$doc.Add('')
$doc.Add('## Shared rosette renderer')
$doc.Add('')
$doc.Add('Every `spiro-*` pattern uses this placement branch; parameters come from the table above.')
$doc.Add('')
$doc.Add('```powershell')
foreach ($l in $drawCode) { $doc.Add($l) }
$doc.Add('```')
$doc.Add('')
$doc.Add('## Rosette palettes')
$doc.Add('')
$doc.Add('```powershell')
foreach ($l in $paletteLines) { $doc.Add($l) }
$doc.Add('```')
$doc.Add('')
$doc.Add('Palette tokens resolve through `Get-SlopDesignToken` in `src/Slop.Design.ps1`.')

[IO.File]::WriteAllText((Join-Path $repo 'animationmotion.md'), (($doc -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
"wrote animationmotion.md ($($doc.Count) lines)"
