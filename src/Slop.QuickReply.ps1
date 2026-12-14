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
    'list your commands'   = 'Tricks start with /: /jump /dance /spin /wave /nod /no /wiggle /bow /pop /heartbeat /saturn /tornado and more. /orbs lists every orb pattern, /feels lists every feeling, /trick <name> runs one by name.'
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
