"""
Tạo file âm thanh MP3 đơn giản cho Pickleball Pro app.
Dùng struct để tạo WAV rồi đổi tên thành MP3 (audioplayers đọc được cả hai).
"""
import struct
import math
import os
import wave

OUTPUT_DIR = "assets/sounds"
os.makedirs(OUTPUT_DIR, exist_ok=True)

SAMPLE_RATE = 44100

def make_tone(freq=440, duration=0.15, volume=0.4, fade=True):
    """Tạo sine wave tone."""
    n = int(SAMPLE_RATE * duration)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        val = math.sin(2 * math.pi * freq * t)
        # Fade in/out
        if fade:
            env = 1.0
            fade_samples = int(SAMPLE_RATE * 0.02)
            if i < fade_samples:
                env = i / fade_samples
            elif i > n - fade_samples:
                env = (n - i) / fade_samples
            val *= env
        samples.append(int(val * volume * 32767))
    return samples

def make_double_tone(f1, f2, duration=0.2, volume=0.35):
    n = int(SAMPLE_RATE * duration)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        val = (math.sin(2*math.pi*f1*t) + math.sin(2*math.pi*f2*t)) / 2
        fade_s = int(SAMPLE_RATE * 0.02)
        env = 1.0
        if i < fade_s: env = i / fade_s
        elif i > n - fade_s: env = (n - i) / fade_s
        samples.append(int(val * volume * 32767))
    return samples

def make_sweep(f_start, f_end, duration=0.2, volume=0.35):
    n = int(SAMPLE_RATE * duration)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = f_start + (f_end - f_start) * (i / n)
        val = math.sin(2 * math.pi * freq * t)
        fade_s = int(SAMPLE_RATE * 0.02)
        env = 1.0
        if i < fade_s: env = i / fade_s
        elif i > n - fade_s: env = (n - i) / fade_s
        samples.append(int(val * volume * 32767))
    return samples

def make_silent(duration=0.1):
    return [0] * int(SAMPLE_RATE * duration)

def save_wav(filename, samples):
    path = os.path.join(OUTPUT_DIR, filename)
    with wave.open(path, 'w') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        data = struct.pack(f'<{len(samples)}h', *samples)
        f.writeframes(data)
    print(f"  ✓ {filename}")
    return path

# Định nghĩa từng âm thanh
sounds = {
    "like.mp3":             make_tone(880, 0.12, 0.4),
    "unlike.mp3":           make_tone(440, 0.10, 0.3),
    "notification.mp3":     make_double_tone(660, 880, 0.18),
    "message_sent.mp3":     make_tone(660, 0.10, 0.35),
    "message_received.mp3": make_double_tone(520, 660, 0.15),
    "login_success.mp3":    make_sweep(440, 880, 0.25, 0.4),
    "error.mp3":            make_sweep(440, 220, 0.20, 0.4),
    "friend_accept.mp3":    make_sweep(440, 660, 0.22, 0.4),
    "match_join.mp3":       make_double_tone(440, 660, 0.20),
    "match_leave.mp3":      make_tone(330, 0.15, 0.3),
    "match_create.mp3":     make_sweep(330, 660, 0.25, 0.4),
    "match_complete.mp3":   make_sweep(440, 880, 0.30, 0.45),
    "achievement.mp3":      make_sweep(440, 1100, 0.35, 0.45),
    "wallet_success.mp3":   make_double_tone(660, 990, 0.20),
    "tab_switch.mp3":       make_tone(660, 0.07, 0.25),
}

print(f"\nTạo {len(sounds)} file âm thanh vào {OUTPUT_DIR}/\n")
for name, samples in sounds.items():
    save_wav(name, samples)

print(f"\n✅ Xong! {len(sounds)} file đã được tạo.")
