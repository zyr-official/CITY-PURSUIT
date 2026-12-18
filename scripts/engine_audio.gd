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
    var frequency := 48.0 + speed * 4.1
    var frames := playback.get_frames_available()
    for _i in range(frames):
        phase = fposmod(phase + TAU * frequency / SAMPLE_RATE, TAU)
        var tone := sin(phase) * 0.075 + sin(phase * 2.03) * 0.022
        playback.push_frame(Vector2(tone, tone))
