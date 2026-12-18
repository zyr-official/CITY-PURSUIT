extends AudioStreamPlayer3D

var target: Node3D
var phase := 0.0
const SAMPLE_RATE := 22050.0

func _ready() -> void:
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = SAMPLE_RATE
    generator.buffer_length = 0.18
    stream = generator
    volume_db = -17.0
    max_distance = 55.0
    unit_size = 8.0
    play()

func _process(_delta: float) -> void:
    if not playing or not is_instance_valid(target):
        return
    var playback := get_stream_playback() as AudioStreamGeneratorPlayback
    if playback == null:
        return
    var speed_value: Variant = target.get("current_speed")
    var speed := absf(float(speed_value)) if speed_value != null else 0.0
    var speed_ratio := clampf(speed / 48.0, 0.0, 1.0)
    var frequency := 38.0 + speed * 4.8
    var frames := mini(playback.get_frames_available(), 1024)
    for _i in range(frames):
        phase = fposmod(phase + TAU * frequency / SAMPLE_RATE, TAU)
        var fundamental := sin(phase) * 0.050
        var second_harmonic := sin(phase * 2.0 + 0.18) * 0.024
        var third_harmonic := sin(phase * 3.01) * 0.010
        var pulse := 0.88 + 0.12 * sin(phase * 0.5)
        var tone := (fundamental + second_harmonic + third_harmonic) * pulse * (0.55 + speed_ratio * 0.75)
        playback.push_frame(Vector2(tone, tone))
