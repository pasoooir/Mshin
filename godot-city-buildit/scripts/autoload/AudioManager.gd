extends Node

## Shared audio service for sequenced background music and short gameplay effects.
## Short effects are prepared after startup, one per frame, and generated on demand
## if the player triggers one before the warm-up reaches it.
const MUSIC_TRACK_PATHS := ["res://assets/music/01.mp3", "res://assets/music/02.mp3"]
const SAMPLE_RATE := 22050
const EFFECT_POOL_SIZE := 4
const EFFECT_DURATIONS := {
	"ui_click": 0.10,
	"construction_start": 0.34,
	"construction_complete": 0.72,
	"collect": 0.38,
	"reward": 0.92,
	"error": 0.24
}

var settings_path := "user://audio_settings.cfg"
var sfx_enabled := true
var master_volume := 0.8
var sfx_volume := 0.72
var music_enabled := true
var music_volume := 0.35
var music_loading_started := false
var music_ready := false
var _music_player: AudioStreamPlayer
var _music_streams: Array[AudioStream] = []
var _music_track_index := 0
var audio_ready := false
var _settings_save_timer: Timer
var _effect_players: Array[AudioStreamPlayer] = []
var _effect_streams: Dictionary = {}
var _next_effect_player := 0


func _exit_tree() -> void:
	# AudioStreamPlayer keeps its active AudioStreamPlayback alive independently
	# of the scene tree. Stop playback and release both player and cache references
	# before the autoload is destroyed so shutdown does not leave ObjectDB resources.
	var tree := get_tree()
	var node_added_callback := Callable(self, "_on_node_added")
	if tree != null and tree.node_added.is_connected(node_added_callback):
		tree.node_added.disconnect(node_added_callback)
	for player in _effect_players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_effect_players.clear()
	_effect_streams.clear()
	if is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null
	_music_streams.clear()


func _ready() -> void:
	# City registration uses a paused gameplay tree to block world input.
	# Keep this autoload alive so the active music playback is never paused or restarted.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings_save_timer = Timer.new()
	_settings_save_timer.name = "SettingsSaveDebounce"
	_settings_save_timer.one_shot = true
	_settings_save_timer.wait_time = 0.55
	_settings_save_timer.timeout.connect(_flush_settings_to_disk)
	add_child(_settings_save_timer)
	_load_settings()
	_build_players()
	_build_music_player()
	_connect_game_events()
	get_tree().node_added.connect(_on_node_added)
	_apply_volumes()
	# The game is ready for input immediately. Sound generation is deliberately
	# excluded from startup and spread over subsequent frames.
	audio_ready = true
	call_deferred("_warm_effect_streams")


func _build_music_player() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "BackgroundMusicPlayer"
	_music_player.bus = "Master"
	_music_player.finished.connect(_on_music_track_finished)
	add_child(_music_player)


func start_background_music() -> void:
	# The road-rendering acceptance scene is not an audio test. Keeping its
	# dummy-device renderer free of active MP3 playback also avoids retaining
	# a native audio playback resource while that visual-only process exits.
	if OS.get_environment("MSHIN_DISABLE_BACKGROUND_MUSIC") == "1":
		return
	# Called only after the city and its presentation have finished loading.
	if music_loading_started:
		return
	music_loading_started = true
	call_deferred("_load_background_music")


func _load_background_music() -> void:
	# Queue both tracks together so resource decoding does not block the main thread.
	for track_path in MUSIC_TRACK_PATHS:
		var request_error := ResourceLoader.load_threaded_request(str(track_path), "AudioStream", true)
		if request_error != OK:
			push_warning("Could not queue background music %s: %s" % [track_path, error_string(request_error)])
			return
	for track_path in MUSIC_TRACK_PATHS:
		var path := str(track_path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
			push_warning("Background music failed to load: %s" % path)
			return
		var stream := ResourceLoader.load_threaded_get(path) as AudioStream
		if stream == null:
			push_warning("Background music resource is not an AudioStream: %s" % path)
			return
		_music_streams.append(stream)
	music_ready = _music_streams.size() == MUSIC_TRACK_PATHS.size()
	if music_ready and music_enabled:
		_play_current_music_track()


func _play_current_music_track() -> void:
	if not music_ready or not music_enabled or _music_streams.is_empty() or DisplayServer.get_name() == "headless":
		return
	_music_track_index = posmod(_music_track_index, _music_streams.size())
	_music_player.stop()
	_music_player.stream = _music_streams[_music_track_index]
	_music_player.volume_db = linear_to_db(maxf(music_volume, 0.001))
	_music_player.play()


func _on_music_track_finished() -> void:
	if not music_enabled or not music_ready:
		return
	_music_track_index = (_music_track_index + 1) % _music_streams.size()
	_play_current_music_track()


func _build_players() -> void:
	for index in range(EFFECT_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "EffectPlayer%d" % index
		player.bus = "Master"
		add_child(player)
		_effect_players.append(player)


func _warm_effect_streams() -> void:
	for effect_id in EFFECT_DURATIONS.keys():
		if not is_inside_tree():
			return
		if not _effect_streams.has(effect_id):
			_effect_streams[effect_id] = _generate_effect_stream(str(effect_id), float(EFFECT_DURATIONS[effect_id]))
		# Yield between effects so synthesis cannot hold the startup frame.
		await get_tree().process_frame


func _generate_effect_stream(kind: String, duration: float) -> AudioStreamWAV:
	var sample_count := maxi(1, roundi(SAMPLE_RATE * duration))
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)
	for sample_index in range(sample_count):
		var time := float(sample_index) / float(SAMPLE_RATE)
		var value := 0.0
		match kind:
			"ui_click":
				value = sin(TAU * lerpf(1050.0, 720.0, time / duration) * time) * (1.0 - time / duration) * 0.20
			"construction_start":
				var envelope := maxf(0.0, 1.0 - time / duration)
				value = (sin(TAU * 180.0 * time) * 0.55 + sin(TAU * 270.0 * time) * 0.25) * envelope * 0.28
			"construction_complete":
				var notes := [523.25, 659.25, 783.99]
				var note_index := mini(2, int(floor(time / 0.20)))
				var local_time := fmod(time, 0.20)
				value = sin(TAU * float(notes[note_index]) * time) * exp(-local_time * 5.0) * 0.24
			"collect":
				value = (sin(TAU * 880.0 * time) + sin(TAU * 1174.66 * time) * 0.45) * exp(-time * 8.0) * 0.18
			"reward":
				var reward_notes := [523.25, 659.25, 783.99, 1046.50]
				var reward_index := mini(3, int(floor(time / 0.20)))
				value = sin(TAU * float(reward_notes[reward_index]) * time) * exp(-fmod(time, 0.20) * 3.2) * 0.22
			"error":
				value = (sin(TAU * 220.0 * time) + sin(TAU * 164.81 * time) * 0.4) * (1.0 - time / duration) * 0.18
		var fade := minf(1.0, time * 45.0) * minf(1.0, (duration - time) * 18.0)
		pcm.encode_s16(sample_index * 2, roundi(clampf(value * fade, -1.0, 1.0) * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm
	return stream


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var callback := Callable(self, "play_ui_click")
		if not node.is_connected("pressed", callback):
			node.pressed.connect(callback)


func _connect_game_events() -> void:
	_connect_signal(BuildManager, "construction_started", _on_construction_started)
	_connect_signal(BuildManager, "construction_finished", _on_construction_finished)
	_connect_signal(ProductionManager, "item_produced", _on_item_produced)
	_connect_signal(EconomyManager, "transaction_completed", _on_transaction_completed)
	_connect_signal(GameManager, "level_up_rewarded", _on_level_up_rewarded)
	_connect_signal(AchievementManager, "achievement_unlocked", _on_achievement_unlocked)


func _connect_signal(source: Object, signal_name: StringName, callback: Callable) -> void:
	if source == null or not source.has_signal(signal_name):
		return
	if not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _apply_volumes() -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_mute(master_bus, master_volume <= 0.001)
		AudioServer.set_bus_volume_db(master_bus, linear_to_db(maxf(master_volume, 0.001)))
	for player in _effect_players:
		player.volume_db = linear_to_db(maxf(sfx_volume, 0.001))
	if is_instance_valid(_music_player):
		_music_player.volume_db = linear_to_db(maxf(music_volume, 0.001))
		if not music_enabled:
			_music_player.stop()
		elif music_ready and not _music_player.playing:
			_play_current_music_track()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save_settings()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save_settings()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	_save_settings()


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if not music_enabled and is_instance_valid(_music_player):
		_music_player.stop()
	elif music_enabled and music_ready and (not is_instance_valid(_music_player) or not _music_player.playing):
		_play_current_music_track()
	_save_settings()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	if is_instance_valid(_music_player):
		_music_player.volume_db = linear_to_db(maxf(music_volume, 0.001))
	_save_settings()


func play_ui_click() -> void:
	_play_effect("ui_click")


func play_error() -> void:
	_play_effect("error")


func _play_effect(effect_id: String) -> void:
	if not sfx_enabled or _effect_players.is_empty() or not EFFECT_DURATIONS.has(effect_id):
		return
	if not _effect_streams.has(effect_id):
		_effect_streams[effect_id] = _generate_effect_stream(effect_id, float(EFFECT_DURATIONS[effect_id]))
	# Headless CI has no audible output device. Avoid creating native playback
	# instances there while still exercising effect generation and cache behavior.
	if DisplayServer.get_name() == "headless":
		return
	var player := _effect_players[_next_effect_player]
	_next_effect_player = (_next_effect_player + 1) % _effect_players.size()
	player.stop()
	player.stream = _effect_streams[effect_id]
	player.volume_db = linear_to_db(maxf(sfx_volume, 0.001))
	player.play()


func _on_construction_started(_building_id: String) -> void:
	_play_effect("construction_start")


func _on_construction_finished(_building_id: String) -> void:
	_play_effect("construction_complete")


func _on_item_produced(_item_id: String, _amount: int) -> void:
	_play_effect("collect")


func _on_transaction_completed(transaction_type: String, _amount: int) -> void:
	if transaction_type == "simoleons_gain":
		_play_effect("collect")


func _on_level_up_rewarded(_new_level: int, _simoleons: int, _keys: int) -> void:
	_play_effect("reward")


func _on_achievement_unlocked(_id: String, _title: String, _simoleons: int, _xp: int) -> void:
	_play_effect("reward")


func is_audio_ready() -> bool:
	return audio_ready and _effect_players.size() == EFFECT_POOL_SIZE


func get_audio_status() -> Dictionary:
	return {
		"ready": is_audio_ready(),
		"background_music_enabled": music_enabled,
		"music_loading_started": music_loading_started,
		"music_ready": music_ready,
		"music_track_count": _music_streams.size(),
		"music_track_index": _music_track_index,
		"background_ambience_enabled": false,
		"sfx_enabled": sfx_enabled,
		"effect_count": _effect_streams.size(),
		"effect_cache_ready": _effect_streams.size() == EFFECT_DURATIONS.size(),
		"effect_player_count": _effect_players.size()
	}


func set_player_scope(path: String) -> void:
	settings_path = path
	sfx_enabled = true
	master_volume = 0.8
	sfx_volume = 0.72
	music_enabled = true
	music_volume = 0.35
	_load_settings()
	if audio_ready:
		_apply_volumes()


func to_save_dict() -> Dictionary:
	return {
		"sfx_enabled": sfx_enabled,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"music_enabled": music_enabled,
		"music_volume": music_volume
	}


func from_save_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	sfx_enabled = bool(data.get("sfx_enabled", true))
	master_volume = clampf(float(data.get("master_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(data.get("sfx_volume", 0.72)), 0.0, 1.0)
	music_enabled = bool(data.get("music_enabled", true))
	music_volume = clampf(float(data.get("music_volume", 0.35)), 0.0, 1.0)
	if audio_ready:
		_apply_volumes()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK:
		return
	sfx_enabled = bool(config.get_value("audio", "sfx_enabled", sfx_enabled))
	master_volume = clampf(float(config.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	music_enabled = bool(config.get_value("audio", "music_enabled", music_enabled))
	music_volume = clampf(float(config.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)


func _save_settings() -> void:
	# Debounce slider writes so a drag produces one durable save.
	if is_instance_valid(_settings_save_timer):
		_settings_save_timer.start(0.55)
	else:
		_flush_settings_to_disk()


func _flush_settings_to_disk() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "sfx_enabled", sfx_enabled)
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "music_enabled", music_enabled)
	config.set_value("audio", "music_volume", music_volume)
	var directory := ProjectSettings.globalize_path(settings_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(directory)
	var error := config.save(settings_path)
	if error != OK:
		push_warning("Audio settings could not be saved: %s" % error)
	elif SaveManager.persistence_ready and not SaveManager.save_game():
		push_warning("Audio settings were updated in memory but the city JSON could not be saved.")
