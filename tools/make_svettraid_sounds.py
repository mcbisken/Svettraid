"""Räknar fram Svettraids ljud i Svettraid/Media:

  Alarm.ogg    på dig / det farligaste (tre snabba höga toner)
  Warning.ogg  hög nivå (två fallande toner)
  Info.ogg     mellannivå (en ton)
  Soft.ogg     låg nivå, "snart" (mjukt tick)
  Tick.ogg     nedräkning
  Go.ogg       pull (stigande ackord)
  Ready.ogg    ready check, pausen slut (två stigande toner)
  V_*.ogg      röster: två korta toner och sedan en röst som säger vad som hände ("Fixate on you. Run.")

Rösterna spelas av spelet självt när en debuff landar på dig (C_UnitAuras.AddAuraSound): den vägen tar
bara en ljudfil, och addonet får aldrig veta att det hände, så filen måste säga allt. Texterna står i
VOICES nedan och ska vara samma som i Svettraid/Modules/OnYou.lua.

Rösten kommer från Windows egen talsyntes (System.Speech via PowerShell). Finns den inte (annat
operativsystem) blir röstfilerna larmtonen i stället, så att filerna alltid finns.

Kör:  python tools/make_svettraid_sounds.py   (kräver numpy och soundfile)
"""
import os
import subprocess
import tempfile

import numpy as np
import soundfile as sf

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Svettraid", "Media")

VOICES = {
    "V_Fixate": "Fixate on you. Run.",
    "V_RunOut": "On you. Run out.",
    "V_Bomb": "Bomb on you. Run out.",
    "V_Edge": "On you. Go to the edge.",
    "V_Water": "On you. Into the water.",
    "V_Curse": "Curse on you.",
    "V_Marked": "You are marked.",
    "V_Away": "On you. Keep away from others.",
    "V_Trapped": "You are trapped.",
    "V_Move": "Move.",
}


def tone(freq, seconds, decay, bite=0.0):
    """En ton: grundton + övertoner som klingar av. bite > 0 ger en vassare klang (larm)."""
    t = np.arange(int(RATE * seconds)) / RATE
    wave = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 2 * t) + 0.12 * np.sin(2 * np.pi * freq * 3 * t)
    if bite:
        wave += bite * np.sign(np.sin(2 * np.pi * freq * t)) * 0.5
    attack = np.minimum(1.0, t / 0.005)
    return wave * attack * np.exp(-t * decay)


def mix(seconds, notes, level):
    """Lägger toner (start, frekvens, längd, avklingning[, bite]) på varandra och tonar ut slutet."""
    total = np.zeros(int(RATE * seconds))
    for note in notes:
        start, freq, length, decay = note[:4]
        wave = tone(freq, length, decay, note[4] if len(note) > 4 else 0.0)
        at = int(RATE * start)
        total[at:at + len(wave)] += wave[:len(total) - at]
    total *= np.minimum(1.0, (len(total) - np.arange(len(total))) / (RATE * 0.04))
    return level * total / np.max(np.abs(total))


def alarm():
    return mix(0.62, [(0.00, 1396.91, 0.16, 9.0, 0.5), (0.17, 1396.91, 0.16, 9.0, 0.5), (0.34, 1760.0, 0.26, 8.0, 0.5)], 0.75)


def warning():
    return mix(0.6, [(0.00, 987.77, 0.3, 8.0, 0.25), (0.18, 783.99, 0.4, 7.0, 0.25)], 0.65)


def info():
    return mix(0.45, [(0.00, 880.0, 0.42, 8.0)], 0.5)


def soft():
    return mix(0.25, [(0.00, 659.26, 0.22, 18.0)], 0.4)


def tick():
    return mix(0.12, [(0.00, 1046.5, 0.1, 30.0)], 0.5)


def go():
    return mix(0.8, [(0.00, 523.25, 0.6, 5.0), (0.00, 659.26, 0.6, 5.0), (0.08, 783.99, 0.65, 5.0), (0.16, 1046.5, 0.6, 5.0)], 0.65)


def ready():
    return mix(0.7, [(0.00, 587.33, 0.45, 8.0), (0.13, 880.0, 0.55, 7.0)], 0.55)


def attention():
    """Två korta toner före rösten, så att man hinner lyssna."""
    return mix(0.3, [(0.00, 1396.91, 0.12, 12.0, 0.4), (0.13, 1760.0, 0.15, 11.0, 0.4)], 0.7)


def speak_all(folder):
    """Låter Windows talsyntes skriva en WAV per röst i folder. Ger True om det gick."""
    lines = [
        "Add-Type -AssemblyName System.Speech",
        "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer",
        "$f = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(44100,"
        " [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)",
        "$s.Rate = 1",
    ]
    for name, text in VOICES.items():
        wav = os.path.join(folder, name + ".wav").replace("'", "''")
        lines.append("$s.SetOutputToWaveFile('%s', $f); $s.Speak('%s')" % (wav, text.replace("'", "''")))
    lines.append("$s.SetOutputToNull(); $s.Dispose()")
    try:
        done = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command", "; ".join(lines)],
                              capture_output=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        return False
    return done.returncode == 0


def trim(wave, floor=0.01):
    """Tystnaden före och efter talet bort."""
    loud = np.nonzero(np.abs(wave) > floor * np.max(np.abs(wave)))[0]
    if len(loud) == 0:
        return wave
    return wave[max(0, loud[0] - 200):loud[-1] + 2000]


def voice(wav_path):
    """Två toner, en kort paus, och rösten (normaliserad)."""
    speech, rate = sf.read(wav_path, dtype="float64")
    if speech.ndim > 1:
        speech = speech.mean(axis=1)
    if rate != RATE:
        # Enkel omsampling (linjär): räcker för tal
        x = np.linspace(0, len(speech) - 1, int(len(speech) * RATE / rate))
        speech = np.interp(x, np.arange(len(speech)), speech)
    speech = trim(speech)
    speech = 0.9 * speech / np.max(np.abs(speech))
    speech *= np.minimum(1.0, (len(speech) - np.arange(len(speech))) / (RATE * 0.03))
    return np.concatenate([attention(), np.zeros(int(RATE * 0.06)), speech])


def write(name, wave):
    path = os.path.join(OUT, name + ".ogg")
    sf.write(path, wave.astype(np.float32), RATE, format="OGG", subtype="VORBIS")
    print("%s  %.2f s" % (path, len(wave) / RATE))


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, wave in (("Alarm", alarm()), ("Warning", warning()), ("Info", info()), ("Soft", soft()), ("Tick", tick()),
                       ("Go", go()), ("Ready", ready())):
        write(name, wave)
    with tempfile.TemporaryDirectory() as folder:
        spoken = speak_all(folder)
        if not spoken:
            print("no Windows speech synthesis: the voice files become the alarm tone")
        for name in VOICES:
            wav = os.path.join(folder, name + ".wav")
            if spoken and os.path.exists(wav) and os.path.getsize(wav) > 1000:
                write(name, voice(wav))
            else:
                write(name, alarm())


if __name__ == "__main__":
    main()
