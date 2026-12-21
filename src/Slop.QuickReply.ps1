# src/Slop.QuickReply.ps1
# Static quick replies: facts about Sloppy that never change with the user or
# the machine. Anything about their files, settings, folders or system must go
# through the real tools instead - a canned phrase there would be a lie.
$ErrorActionPreference = 'Stop'

$script:SlopQuickReplyIdentity = 'Sloppy! Small kawaii creature. Part pet, part helper. Me live on your desktop, not in cloud. nya~'
$script:SlopQuickReplySpecs = 'Sloppy is a Windows desktop companion: PowerShell + WPF front end, a local brain on your own machine by default, OpenCode when you connect it, local Whisper for voice. No cloud. No telemetry.'

$script:SlopQuickReplyText = @{
    'who are you'          = $script:SlopQuickReplyIdentity
    'what are you'         = $script:SlopQuickReplyIdentity
    'what can you do'      = 'Sloppy can chat, look around your computer when you allow it, do tricks, keep little memories local, and hand big jobs to OpenCode. You set what Sloppy can touch in Settings.'
    'what are you good at' = 'Little things: chat, quick looks at files, tricks, company. Big jobs go to OpenCode.'
    'list your commands'   = 'Try /help for the fun ones and /control for everything: tricks, orb patterns, feelings, chat buttons and the phrases I understand.'
    'show me your specs'   = $script:SlopQuickReplySpecs
    'what are your specs'  = $script:SlopQuickReplySpecs
}

$script:SlopQuickReplyTricks = @{
    'do some tricks' = 'dance'
    'do a trick'     = 'dance'
    'show me a trick' = 'dance'
}

function Resolve-SlopQuickReply {
    # Tight matching on purpose: only a whole normalized phrase hits, so a real
    # question still reaches the model.
    param([AllowEmptyString()][string]$Text)
    $key = ([string]$Text).Trim().ToLowerInvariant()
    $key = $key -replace '^hey\s+', ''
    $key = $key -replace '^sloppy[,!\s]+', ''
    $key = $key -replace '[!?.,~]+$', ''
    $key = $key -replace '\s+', ' '
    if ($script:SlopQuickReplyTricks.ContainsKey($key)) {
        return @{ Kind = 'trick'; Trick = [string]$script:SlopQuickReplyTricks[$key] }
    }
    if ($script:SlopQuickReplyText.ContainsKey($key)) {
        return @{ Kind = 'text'; Text = [string]$script:SlopQuickReplyText[$key] }
    }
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
