# src/Slop.QuickReply.ps1
# Static quick replies: facts about Sloppy that never change with the user or
# the machine. Anything about their files, settings, folders or system must go
# through the real tools instead - a canned phrase there would be a lie.
$ErrorActionPreference = 'Stop'

$script:SlopQuickReplyText = @{
    'what are you good at' = 'Finding and reading files you ask about, checking this PC, remembering things, chatting and tricks. With OpenCode connected: bigger jobs - editing files, running commands and searching the web - each with your permission.'
    'list your commands'   = 'Try /help for the fun ones and /control for everything: tricks, orb patterns, feelings, chat buttons and the phrases I understand.'
}

$script:SlopQuickReplyTricks = @{
    'do some tricks' = 'dance'
    'do a trick'     = 'dance'
    'show me a trick' = 'dance'
}

function Get-SlopQuickReplyAnswer {
    # Answers that depend on the machine read the live config (identity,
    # personality, tier, model, tool switches) so Sloppy states what is true
    # right now instead of repeating a slogan that may be stale.
    param(
        [Parameter(Mandatory)][string]$Key,
        [hashtable]$Config = @{},
        [string]$ModelName = ''
    )
    $name = if (-not [string]::IsNullOrWhiteSpace([string]$Config.name)) { [string]$Config.name } else { 'Sloppy' }
    $personality = if (-not [string]::IsNullOrWhiteSpace([string]$Config.personality)) { [string]$Config.personality } else { 'calm' }
    $brain = if (-not [string]::IsNullOrWhiteSpace([string]$Config.brain)) { [string]$Config.brain } else { 'builtin' }
    switch ($Key) {
        'who are you' {
            return "$name - your desktop companion. Small kawaii creature, real personality (currently '$personality'), living on this PC, not in the cloud."
        }
        'what can you do' {
            $toggles = if ($Config.capabilityToggles -is [hashtable]) { $Config.capabilityToggles } else { @{} }
            $enabled = if (Get-Command Get-SlopTier1EnabledTools -ErrorAction SilentlyContinue) { @(Get-SlopTier1EnabledTools -Toggles $toggles) } else { @() }
            # Plain words, not tool ids: the switches are the only thing a person set.
            $switches = if (Get-Command Get-SlopTier1ToolSwitches -ErrorAction SilentlyContinue) { Get-SlopTier1ToolSwitches } else { @{} }
            $plain = @()
            if (@($switches.FileTools | Where-Object { $enabled -contains $_ }).Count) { $plain += 'find and read files' }
            if (@($switches.MemoryTools | Where-Object { $enabled -contains $_ }).Count) { $plain += 'read my memory' }
            if (@($switches.SystemTools | Where-Object { $enabled -contains $_ }).Count) { $plain += 'check this machine' }
            $toolText = if ($plain.Count) { $plain -join ', ' } else { 'no computer tools' }
            $modelText = if (-not [string]::IsNullOrWhiteSpace($ModelName)) { " ($ModelName)" } else { '' }
            return "Right now: chat and tricks always; computer: $toolText; brain: $brain$modelText. You set what I can touch in Settings."
        }
        'what are you good at' { return 'On this PC: finding and reading files you ask about, checking the machine, remembering, chatting and tricks. With OpenCode: bigger jobs - edits, commands, web search - each with your permission.' }
        'list your commands' { return 'Try /help for the fun ones and /control for everything: tricks, orb patterns, feelings, chat buttons and the phrases I understand.' }
        'show me your specs' {
            $modelText = if (-not [string]::IsNullOrWhiteSpace($ModelName)) { " Brain now: $brain ($ModelName)." } else { " Brain now: $brain." }
            return 'Sloppy is a Windows desktop companion: PowerShell + WPF front end, a local brain on your own machine by default, OpenCode when you connect it, local Whisper for voice. No cloud. No telemetry.' + $modelText
        }
    }
    return $null
}

function Resolve-SlopQuickReply {
    # Tight matching on purpose: only a whole normalized phrase hits, so a real
    # question still reaches the model.
    param([AllowEmptyString()][string]$Text, [hashtable]$Config = @{})
    $key = ([string]$Text).Trim().ToLowerInvariant()
    $key = $key -replace '^hey\s+', ''
    $key = $key -replace '^sloppy[,!\s]+', ''
    $key = $key -replace '[!?.,~]+$', ''
    $key = $key -replace '\s+', ' '
    if ($script:SlopQuickReplyTricks.ContainsKey($key)) {
        return @{ Kind = 'trick'; Trick = [string]$script:SlopQuickReplyTricks[$key] }
    }
    if ($key -eq 'what are you') { $key = 'who are you' }
    if ($key -eq 'what are your specs') { $key = 'show me your specs' }
    if ($script:SlopQuickReplyText.ContainsKey($key)) {
        return @{ Kind = 'text'; Text = [string]$script:SlopQuickReplyText[$key] }
    }
    $model = if ([string]$Config.brain -eq 'builtin') { [string]$Config.localModelName }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$Config.model)) { [string]$Config.model }
        else { [string]$Config.modelName }
    $answer = Get-SlopQuickReplyAnswer -Key $key -Config $Config -ModelName $model
    if ($null -ne $answer) { return @{ Kind = 'text'; Text = $answer } }
    return $null
}

function Get-SlopTrickNames {
    # Keep in step with Invoke-SlopTrick's ValidateSet (guarded by a test).
    return @(
        'jump', 'dance', 'spin', 'wave', 'nod', 'no', 'wiggle', 'bow', 'startle',
        'sleepy', 'peekaboo', 'celebrate', 'flip', 'stretch', 'squish', 'beckon',
        'pop', 'heartbeat', 'saturn', 'tornado', 'rosette', 'lotus', 'weave',
        'bloom', 'comet', 'strobe', 'cascade'
    )
}

function Get-SlopCommandCatalogText {
    # One catalog, two depths: /help is the curated fun-and-useful shortlist,
    # /control is everything (and the deck's Control tab shows the same text).
    param([ValidateSet('help', 'control')][string]$Scope = 'help')
    if ($Scope -eq 'help') {
        return @(
            'Sloppy - things worth knowing:'
            '/orbs - every orb pattern      /feels - every feeling'
            '/dance /wave /jump /celebrate - a few tricks (all: /control)'
            'Ask me: "what time is it" or "where is report.pdf in D:\Docs"'
            '/remember <thing> - keep it in your long-term memory'
            'Say "Sloppy, shutdown" to leave cleanly.'
            '/control - everything I can do'
        ) -join "`n"
    }
    $tricks = (Get-SlopTrickNames | ForEach-Object { "/$_" }) -join ' '
    $orbs = if ($script:SlopFacePatterns) { Get-SlopOrbCatalogText } else { 'Use /orbs in the app for every pattern.' }
    $feels = if ($script:SlopFeelCatalog) { @($script:SlopFeelCatalog.Keys | Sort-Object) -join ', ' } else { 'Use /feels in the app for every state.' }
    return @(
        'Sloppy controls - everything I can do'
        ''
        'What I am for:'
        '  Ask me in plain words. I use the real tool and tell you what I found - I never guess.'
        '  Try: "what time is it", "check the battery", "what is running", "where is report.pdf in D:\Docs", "read C:\notes.txt".'
        ''
        'What I can do for you:'
        '  On this PC: find files, search inside them, read a file (or a slice), check time/battery/ports/processes, remember things.'
        '  Read out: I can summarise a file or go through it start to end; spoken replies are optional.'
        '  With OpenCode connected: edit files, run commands, search the web and give you links - each one needs your OK first.'
        ''
        'The chat window:'
        '  Top buttons: the circle shows just me, the chat line opens the chat, the square fills the screen, X exits.'
        '  Drag me or the chat window anywhere. Esc closes the chat.'
        '  The box below: type, or press the mic and talk. Send sends it, Stop halts a reply, Hush stops my voice.'
        '  The menu button (three lines) opens the control deck: Settings, Customize, Privacy, Tools, Control, Exit.'
        ''
        "Tricks (or /trick <name>):"
        "  $tricks"
        ''
        'Orbs:'
        "  $orbs"
        ''
        'Feelings:'
        "  /feel <state> plays one; /feels lists them all. States: $feels"
        ''
        'Look:'
        '  /color <name> changes my accent colour (it sticks); /colors lists them.'
        ''
        'Memory:'
        '  /remember <thing> - I keep it in my long-term memory and bring it back in later chats.'
        '  I can also read my memory files when you ask me to.'
        ''
        'Leaving:'
        '  Say "Sloppy, shutdown" then yes / y / confirm, press X, or use the tray icon > Exit.'
        ''
        '/help shows the highlights. /control (or this Control tab) shows everything.'
    ) -join "`n"
}
