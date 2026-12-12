# Generates animationtuning.md: every tweakable parameter for tricks and orb
# patterns, pulled from the source so it cannot drift from what ships.
# Usage: pwsh -File tools/gen-animation-tuning.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$motionPath = Join-Path $repo 'src/Slop.Motion.ps1'
$facePath = Join-Path $repo 'src/Slop.Face.ps1'
$designPath = Join-Path $repo 'src/Slop.Design.ps1'
$motion = Get-Content $motionPath
$face = Get-Content $facePath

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
            $out[$cur] = [Collections.Generic.List[object]]::new()
            $out[$cur].Add([pscustomobject]@{ Line = $i + 1; Text = $Lines[$i] })
            continue
        }
        if ($null -ne $cur) { $out[$cur].Add([pscustomobject]@{ Line = $i + 1; Text = $Lines[$i] }) }
    }
    return $out
}

# ---- trick switch ----
# Stop at the switch's own closing brace; reaching for the next landmark made
# the last case swallow the hop timeline that follows the switch.
$tStart = Find-LineIdx $motion { param($l) $l -match '^\s*switch \(\$State\.Trick\) \{' }
$tEnd = Find-LineIdx $motion { param($l) $l -match '^ {8}\}$' } ($tStart + 1)
if ($tEnd -lt 0) { throw 'trick switch close not found' }
$trickCases = Get-Cases $motion ($tStart + 1) $tEnd 12

# ---- durations ----
# Names, durations and order all come from the duration table in source order.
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

# ---- start states ----
$invoke = Find-LineIdx $motion { param($l) $l -match '^function Invoke-SlopTrick' }
$stStart = Find-LineIdx $motion { param($l) $l -match '^\s*switch \(\$Trick\) \{' } $invoke
$stEnd = Find-LineIdx $motion { param($l) $l -match '^    \}' } ($stStart + 1)
$startCases = Get-Cases $motion ($stStart + 1) $stEnd 8

# ---- hop classes ----
$jumpTricks = @(); $hopTricks = @()
$inList = ''
foreach ($l in $motion) {
    if ($l -match '\$script:SlopJumpTricks = @\(') { $inList = 'jump' }
    elseif ($l -match '\$script:SlopHopTricks = @\(') { $inList = 'hop' }
    if ($inList) {
        foreach ($m in [regex]::Matches($l, "'([a-z0-9-]+)'")) {
            if ($inList -eq 'jump') { $jumpTricks += $m.Groups[1].Value } else { $hopTricks += $m.Groups[1].Value }
        }
        if ($l -match '\)\s*$' -and $l -notmatch '= @\(') { $inList = '' }
        elseif ($l -match '^\s*\)') { $inList = '' }
    }
}

# ---- orb phases ----
$orb = @{}
$inTable = $false
foreach ($l in $motion) {
    if ($l -match '\$script:SlopTrickOrbPhases') { $inTable = $true; continue }
    if ($inTable -and $l.Trim() -eq '}') { break }
    if (-not $inTable) { continue }
    $m = [regex]::Match($l, "^\s*'([a-z0-9-]+)'\s*=\s*(.+)$")
    if (-not $m.Success) { continue }
    $orb[$m.Groups[1].Value] = @([regex]::Matches($m.Groups[2].Value, "Until = ([0-9.]+); Pattern = '([a-z0-9-]+)'; Speed = ([0-9.]+)") | ForEach-Object {
        [pscustomobject]@{ Until = [double]$_.Groups[1].Value; Pattern = $_.Groups[2].Value; Speed = $_.Groups[3].Value }
    })
}

# ---- aliases ----
$aliases = @{}
foreach ($l in $motion) {
    $m = [regex]::Match($l, "^\s*'([a-z ]+)'\s*\{\s*return '([a-z0-9-]+)'\s*\}")
    if ($m.Success) { $aliases[$m.Groups[1].Value] = $m.Groups[2].Value }
}

# ---- face ----
$fStart = Find-LineIdx $face { param($l) $l -match '^\s*switch \(\$Pattern\) \{' }
$fEnd = Find-LineIdx $face { param($l) $l -match '^        \}' } ($fStart + 1)
$faceCases = Get-Cases $face ($fStart + 1) $fEnd 12
$spiro = @{}
$spiroLines = @{}
for ($i = 0; $i -lt $face.Count; $i++) {
    $m = [regex]::Match($face[$i], "^\s*'(spiro-[a-z]+)'\s*=\s*(\@\{.+\})$")
    if ($m.Success) { $spiro[$m.Groups[1].Value] = $m.Groups[2].Value; $spiroLines[$m.Groups[1].Value] = $i + 1 }
}

$trickOrder = @($durations.Keys)
$patternOrder = @('scattered','ring','cluster','line','spiral','wave','orbit','pulse','double-ring','grid','cross','star','heart','figure8','vortex','random-walk','breath','zigzag','flower','helix','diamond','triangle','crescent','burst','smile','spiro-calm','spiro-orbit','spiro-tight','spiro-draw','spiro-helix','spiro-rose','spiro-fade','spiro-shard','spiro-bloom','spiro-heavy','spiro-fever','spiro-contract','spiro-scan')

$doc = [Collections.Generic.List[string]]::new()
$doc.Add('# Animation tuning reference')
$doc.Add('')
$doc.Add('Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + '. Regenerate with `pwsh -File tools/gen-animation-tuning.ps1` after editing the source.')
$doc.Add('')
$doc.Add('Every value below is the value that ships. Line numbers point at the source line to edit.')

$doc.Add('')
$doc.Add('## Global knobs')
$doc.Add('')
$doc.Add('| Knob | Value | Where |')
$doc.Add('|---|---|---|')
$doc.Add('| Spring stiffness (default) | `160.0` | `Slop.Motion.ps1:12` (`SlopSpring`) |')
$doc.Add('| Spring damping (default) | `20.0` | `Slop.Motion.ps1:13` |')
$doc.Add('| Gravity | `620.0` px/s^2 | `Slop.Motion.ps1` airborne branch |')
$doc.Add('| Launch VY (jump class) | `-460.0` | `Slop.Motion.ps1` anticipate branch |')
$doc.Add('| Launch VY (hop class) | `-300.0` | `Slop.Motion.ps1` anticipate branch |')
$doc.Add('| Physics substep | `1/120 s` | `Slop.ps1` motion timer |')
$doc.Add('| Orb blend time | profile: fast `0.20 s` / normal `0.35 s` / elaborate `0.55 s` | `Get-SlopFaceTransitionSeconds` in `Slop.Face.ps1` |')
$doc.Add('| Rosette draw-on time | `0.75 s` | `$script:FaceDrawSeconds` in `Slop.Face.ps1` |')
$doc.Add('| Rosette scale | `0.40 / maxR` | shared rosette placement in `Slop.Face.ps1` |')
$doc.Add('| Rosette Y factor | `0.85` | shared rosette placement |')
$doc.Add('| Rosette phase speed | `0.35 * Speed` | shared rosette placement |')
$doc.Add('')

$doc.Add('### Face motion tables')
$doc.Add('')
$profiles = @($face | Where-Object { $_ -match 'SlopFaceTransitionProfiles\s*=' }) -join ' '
$dynamic = @($face | Where-Object { $_ -match 'SlopFaceDynamicPatterns\s*=' }) -join ' '
$doc.Add(('Transition profiles: `{0}`' -f $profiles.Trim()))
$doc.Add('')
$doc.Add(('Dynamic (particle) patterns: `{0}`' -f $dynamic.Trim()))
$doc.Add('')
$doc.Add('```powershell')
$inAngular = $false
foreach ($l in $face) {
    if ($l -match '\$script:SlopFaceAngular\s*=') { $inAngular = $true }
    if ($inAngular) { $doc.Add($l) }
    if ($inAngular -and $l.Trim() -eq '}') { $inAngular = $false }
}
$doc.Add('```')

$doc.Add('')
$doc.Add('## Tricks')
$doc.Add('')
$doc.Add('| Command | Duration | Hop class | Orb phases |')
$doc.Add('|---|---:|---|---|')
foreach ($name in $trickOrder) {
    $hopClass = if ($jumpTricks -contains $name) { 'jump (-460)' } elseif ($hopTricks -contains $name) { 'hop (-300)' } else { 'none' }
    $orbText = '-'
    if ($orb.ContainsKey($name)) {
        $parts = @(); $from = 0.0
        foreach ($ph in $orb[$name]) {
            $to = if ($ph.Until -ge 99) { 'end' } else { $ph.Until.ToString('0.00') + 's' }
            $parts += ('{0} {1:0.00}-{2} @{3}' -f $ph.Pattern, $from, $to, $ph.Speed)
            $from = $ph.Until
        }
        $orbText = $parts -join ' -> '
    }
    $doc.Add(('| `/{0}` | {1}s | {2} | {3} |' -f $name, $durations[$name], $hopClass, $orbText))
}
$doc.Add('')
$doc.Add('**Aliases:** ' + (($aliases.Keys | Sort-Object | ForEach-Object { '/' + $_ + ' -> /' + $aliases[$_] }) -join ' - '))
$doc.Add('')
$doc.Add('**Retired:** `/dizzy`, `/excited`')

foreach ($name in $trickOrder) {
    $doc.Add('')
    $doc.Add(('### `/{0}` - {1}s' -f $name, $durations[$name]))
    $doc.Add('')
    if ($orb.ContainsKey($name)) {
        $doc.Add('| Orb phase | Until | Pattern | Speed |')
        $doc.Add('|---|---:|---|---:|')
        $from = 0.0
        foreach ($ph in $orb[$name]) {
            $doc.Add(('| {0:0.00}-{1} | {2} | `{3}` | {4} |' -f $from, $(if ($ph.Until -ge 99) { 'end' } else { $ph.Until.ToString('0.00') }), $ph.Until, $ph.Pattern, $ph.Speed))
            $from = $ph.Until
        }
    } else { $doc.Add('No orb phases.') }
    $doc.Add('')
    $doc.Add('Sloppy knobs (`Update-SlopMotionState`):')
    $doc.Add('')
    foreach ($line in $trickCases[$name]) {
        if ($line.Text -match '\$State\.' -and ($line.Text -match '\.Target\s*=' -or $line.Text -match '\$State\.(VY|Phase|FaceExpression)\s*=')) {
            $doc.Add(('`Slop.Motion.ps1:{0}` {1}' -f $line.Line, $line.Text.Trim()))
        }
    }
    if ($startCases.Contains($name)) {
        $doc.Add('')
        $doc.Add('Start state (`Invoke-SlopTrick`):')
        $doc.Add('')
        foreach ($line in $startCases[$name]) {
            if ($line.Text -match '\$State\.') { $doc.Add(('`Slop.Motion.ps1:{0}` {1}' -f $line.Line, $line.Text.Trim())) }
        }
    } else {
        $doc.Add('')
        $doc.Add('No start-state branch - it begins from the current pose.')
    }
}

$doc.Add('')
$doc.Add('## Orb patterns')
$doc.Add('')
$doc.Add('Shared math (`Update-SlopFaceLayer`): dot count from the `face.count` token, `scatter` from `face.scatter`, blend over 0.7 s, radial opacity falloff `1 - 0.55 * distance`.')
$doc.Add('')
foreach ($name in $patternOrder) {
    $key = if ($name -eq 'scattered') { '__default__' } else { $name }
    $doc.Add(('### `{0}`' -f $name))
    $doc.Add('')
    if ($spiro.ContainsKey($name)) {
        $doc.Add(('Spiro parameters (`Slop.Face.ps1:{0}`): `{1}`' -f $spiroLines[$name], $spiro[$name]))
        $doc.Add('')
        $doc.Add('Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.')
    }
    if ($faceCases.Contains($key)) {
        $doc.Add('')
        $doc.Add('Equation:')
        $doc.Add('')
        $doc.Add('```powershell')
        foreach ($line in $faceCases[$key]) { $doc.Add($line.Text) }
        $doc.Add('```')
    }
}
$doc.Add('')
$doc.Add('## Shared rosette placement')
$doc.Add('')
$doc.Add('All `spiro-*` patterns use this branch. Tweak `$scale` (`0.40 / maxR`), the `0.85` Y factor and the `0.35` phase multiplier here:')
$doc.Add('')
$doc.Add('```powershell')
$placement = @()
for ($i = 0; $i -lt $face.Count; $i++) {
    if ($face[$i] -match '^        if \(\$drawOn\) \{') {
        if (($face[$i..([Math]::Min($i + 12, $face.Count - 1))] -join "`n") -match '\$maxR') {
            $e = $i + 1
            while ($e -lt $face.Count -and $face[$e] -notmatch '^        \}') { $e++ }
            $placement = @($face[$i..$e])
            break
        }
    }
}
foreach ($l in $placement) { $doc.Add($l) }
$doc.Add('```')
$doc.Add('')
$doc.Add('## Rosette palettes')
$doc.Add('')
$doc.Add('Edit in `$script:FacePalette` (`Slop.Face.ps1`). Each entry is a list of design-token names resolved by `Get-SlopDesignToken`.')
$doc.Add('')
$doc.Add('```powershell')
$inPal = $false
foreach ($l in $face) {
    if ($l -match '\$script:FacePalette = @\{') { $inPal = $true; continue }
    if ($inPal -and $l.Trim() -eq '}') { break }
    if ($inPal) { $doc.Add($l) }
}
$doc.Add('```')

$out = Join-Path $repo 'animationtuning.md'
[IO.File]::WriteAllText($out, (($doc -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
"wrote $out ($($doc.Count) lines)"
