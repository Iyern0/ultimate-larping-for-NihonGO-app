# Generates the bundled Japanese audio for the stance lessons from
# assets/grammar/lessons.json. Same offline pipeline as gen_grammar_audio.ps1:
# Windows SAPI (Haruka, ja-JP) -> WAV -> ffmpeg MP3.
#   powershell -ExecutionPolicy Bypass -File tool/gen_stance_audio.ps1 [-Force]
param(
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$jsonPath = Join-Path $root 'assets/grammar/lessons.json'
$outDir = Join-Path $root 'assets/audio/grammar'
$tmpDir = Join-Path $env:TEMP 'koe-stance-audio'
New-Item -ItemType Directory -Force -Path $outDir, $tmpDir | Out-Null

$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
if (-not $ffmpeg) { throw 'ffmpeg not found on PATH' }

Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$voice = $synth.GetInstalledVoices() |
    Where-Object { $_.VoiceInfo.Culture -like 'ja-*' } |
    Select-Object -First 1
if (-not $voice) { throw 'no Japanese SAPI voice installed' }
$synth.SelectVoice($voice.VoiceInfo.Name)
$synth.Rate = -1
$synth.Volume = 100

$data = Get-Content -Raw -Encoding UTF8 $jsonPath | ConvertFrom-Json
$clips = [ordered]@{}

foreach ($unit in $data) {
    $clips[$unit.model.audio] = $unit.model.jp
    foreach ($register in $unit.registers) {
        if ($register.audio) { $clips[$register.audio] = $register.jp }
    }
    $clips[$unit.friend.audio] = $unit.friend.jp
}

$made = 0
$skipped = 0

function Export-Clip([string]$file, [string]$text) {
    $mp3 = Join-Path $outDir "$file.mp3"
    if ((Test-Path $mp3) -and -not $Force) { return $false }
    $wav = Join-Path $tmpDir "$file.wav"
    $synth.SetOutputToWaveFile($wav)
    $synth.Speak($text)
    $synth.SetOutputToNull()
    & $ffmpeg -hide_banner -loglevel error -y -i $wav -codec:a libmp3lame -b:a 64k -ar 44100 -ac 1 $mp3
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed for $file" }
    Remove-Item $wav -Force
    return $true
}

foreach ($file in $clips.Keys) {
    $name = [IO.Path]::GetFileNameWithoutExtension($file)
    if (Export-Clip $name $clips[$file]) { $made++ } else { $skipped++ }
}

Write-Host "voice: $($voice.VoiceInfo.Name)"
Write-Host "generated: $made mp3, skipped: $skipped, total in dir: $((Get-ChildItem $outDir -Filter *.mp3).Count)"
