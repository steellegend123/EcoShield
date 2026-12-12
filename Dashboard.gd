extends Control

@onready var health_score_label: RichTextLabel = $MainContainer/StatusCard/StatusLayout/HealthScoreLabel
@onready var fault_reasons_label: RichTextLabel = $MainContainer/StatusCard/StatusLayout/FaultReasons
@onready var health_bar: ProgressBar = $MainContainer/StatusCard/StatusLayout/HealthProgress

@onready var moisture_box: PanelContainer = $MainContainer/MetricsGrid/MoistureBox
@onready var fire_risk_box: PanelContainer = $MainContainer/MetricsGrid/FireRiskBox
@onready var seed_vitality_box: PanelContainer = $MainContainer/MetricsGrid/SeedVitality

@onready var moisture_label: Label = $MainContainer/MetricsGrid/MoistureBox/Label
@onready var fire_risk_label: Label = $MainContainer/MetricsGrid/FireRiskBox/Label
@onready var seed_vitality_label: Label = $MainContainer/MetricsGrid/SeedVitality/Label

@onready var photo_preview: RichTextLabel = $MainContainer/RichTextLabel
@onready var chat_log: RichTextLabel = $MainContainer/ChatContainer/ChatLog
@onready var http_request: HTTPRequest = $HTTPRequest
@onready var scan_button: Button = $ScanButton
@onready var file_dialog: FileDialog = $FileDialog
@onready var main_container: VBoxContainer = $MainContainer
@onready var status_card: PanelContainer = $MainContainer/StatusCard
@onready var metrics_grid: GridContainer = $MainContainer/MetricsGrid
@onready var chat_container: PanelContainer = $MainContainer/ChatContainer

const IMAGE_PICKER_PLUGIN := "GodotGetImage"
const MAX_UPLOAD_IMAGE_DIMENSION := 1024
const UPLOAD_JPEG_QUALITY := 80

# Optional custom window control button references (Assign node paths if using custom window buttons)
@onready var close_button: Button = get_node_or_null("CloseButton")
@onready var minimize_button: Button = get_node_or_null("MinimizeButton")
@onready var maximize_button: Button = get_node_or_null("MaximizeButton")

var sambanova_api_key: String = ""
var android_image_picker: Object
var android_image_menu: PopupMenu
var api_key_dialog: ConfirmationDialog
var api_key_input: LineEdit

const CONFIG_PATH := "user://config.cfg"
const CONFIG_SECTION := "secrets"
const CONFIG_KEY := "sambanova_api_key"

var current_image_base64: String = ""
var current_preview_texture: Texture2D
var current_image_source_path: String = ""


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	_configure_mobile_layout()

	# Configure RichTextLabels to auto-expand vertically
	_configure_rich_labels()

	health_bar.min_value = 0
	health_bar.max_value = 100

	if not scan_button.pressed.is_connected(_on_scan_button_pressed):
		scan_button.pressed.connect(_on_scan_button_pressed)

	if not http_request.request_completed.is_connected(_on_ai_response_received):
		http_request.request_completed.connect(_on_ai_response_received)

	if OS.get_name() == "Android":
		_setup_android_image_picker()

	# Connect window control buttons if present in scene
	if close_button != null and not close_button.pressed.is_connected(_on_close_button_pressed):
		close_button.pressed.connect(_on_close_button_pressed)
	if minimize_button != null and not minimize_button.pressed.is_connected(_on_minimize_button_pressed):
		minimize_button.pressed.connect(_on_minimize_button_pressed)
	if maximize_button != null and not maximize_button.pressed.is_connected(_on_maximize_button_pressed):
		maximize_button.pressed.connect(_on_maximize_button_pressed)

	_setup_file_dialog()
	_load_api_key()

	load_dashboard_data({
		"health_score": 0,
		"status_text": "No Data - Scan Required",
		"moisture": "N/A",
		"moisture_reason": "No analysis yet.",
		"fire_risk": "N/A",
		"fire_risk_reason": "No analysis yet.",
		"seed_vitality": "N/A",
		"seed_vitality_reason": "No analysis yet.",
		"fault_reasons": "No analysis yet."
	}, false)

	_set_log("Select a grassland photo to begin analysis.")


func _configure_mobile_layout() -> void:
	var is_mobile := OS.get_name() == "Android" or get_viewport().get_visible_rect().size.x <= 1200.0
	if not is_mobile:
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var horizontal_margin := 20.0 if viewport_size.x >= 1000.0 else 12.0
	var top_margin := 14.0

	if main_container != null:
		main_container.offset_left = horizontal_margin
		main_container.offset_right = -horizontal_margin
		main_container.offset_top = top_margin
		main_container.offset_bottom = -100.0
		main_container.set("theme_override_constants/separation", 14)

	if status_card != null:
		status_card.custom_minimum_size = Vector2(0, 370)

	if metrics_grid != null:
		metrics_grid.columns = 3
		metrics_grid.set("theme_override_constants/h_separation", 12)
		metrics_grid.set("theme_override_constants/v_separation", 12)

	for card: PanelContainer in [moisture_box, fire_risk_box, seed_vitality_box]:
		if card != null:
			card.custom_minimum_size = Vector2(0, 150)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for label: Label in [moisture_label, fire_risk_label, seed_vitality_label]:
		if label != null:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.set("theme_override_font_sizes/font_size", 34)

	if fault_reasons_label != null:
		fault_reasons_label.custom_minimum_size = Vector2(0, 130)
		fault_reasons_label.custom_maximum_size = Vector2(-1, 150)
		fault_reasons_label.set("theme_override_font_sizes/normal_font_size", 34)
		fault_reasons_label.set("theme_override_font_sizes/bold_font_size", 34)

	if health_score_label != null:
		health_score_label.custom_minimum_size = Vector2(0, 90)
		health_score_label.custom_maximum_size = Vector2(-1, 90)
		health_score_label.set("theme_override_font_sizes/normal_font_size", 34)
		health_score_label.set("theme_override_font_sizes/bold_font_size", 34)

	if health_bar != null:
		health_bar.custom_minimum_size = Vector2(0, 28)
		health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if chat_container != null:
		chat_container.custom_minimum_size = Vector2(0, 170)

	if chat_log != null:
		chat_log.custom_minimum_size = Vector2(0, 150)
		chat_log.custom_maximum_size = Vector2(-1, 180)
		chat_log.set("theme_override_font_sizes/normal_font_size", 34)
		chat_log.set("theme_override_font_sizes/bold_font_size", 34)

	if photo_preview != null:
		photo_preview.custom_minimum_size = Vector2(0, 220)
		photo_preview.custom_maximum_size = Vector2(-1, 240)

	if scan_button != null:
		var button_size := 112.0
		scan_button.custom_minimum_size = Vector2(button_size, button_size)
		scan_button.custom_maximum_size = Vector2(button_size, button_size)
		scan_button.offset_left = -button_size * 0.5
		scan_button.offset_right = button_size * 0.5
		scan_button.offset_top = -button_size - 18.0
		scan_button.offset_bottom = -18.0


func _configure_rich_labels() -> void:
	if health_score_label != null:
		health_score_label.fit_content = true
		health_score_label.scroll_active = false
	
	if fault_reasons_label != null:
		fault_reasons_label.fit_content = true
		fault_reasons_label.scroll_active = false


func _load_api_key() -> void:
	if not sambanova_api_key.strip_edges().is_empty():
		return

	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		_create_default_config()
		return

	sambanova_api_key = str(cfg.get_value(CONFIG_SECTION, CONFIG_KEY, "")).strip_edges()


func _create_default_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(CONFIG_SECTION, CONFIG_KEY, "")
	cfg.save(CONFIG_PATH)


func _setup_file_dialog() -> void:
	if file_dialog == null:
		return

	if OS.get_name() == "Android":
		file_dialog.use_native_dialog = false
		return

	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.use_native_dialog = true
	file_dialog.filters = PackedStringArray([
		"*.jpg ; JPEG Images",
		"*.jpeg ; JPEG Images",
		"*.png ; PNG Images",
		"*.webp ; WEBP Images"
	])

	if not file_dialog.file_selected.is_connected(_on_file_dialog_file_selected):
		file_dialog.file_selected.connect(_on_file_dialog_file_selected)


func _setup_android_image_picker() -> void:
	if not Engine.has_singleton(IMAGE_PICKER_PLUGIN):
		_set_log("[color=red]Android image picker is unavailable in this build.[/color]")
		return

	android_image_picker = Engine.get_singleton(IMAGE_PICKER_PLUGIN)
	android_image_picker.connect(
		"image_request_completed",
		Callable(self, "_on_android_image_request_completed")
	)
	android_image_picker.connect("error", Callable(self, "_on_android_image_picker_error"))

	android_image_menu = PopupMenu.new()
	android_image_menu.add_item("Choose from gallery", 0)
	android_image_menu.add_item("Take a photo", 1)
	android_image_menu.id_pressed.connect(_on_android_image_menu_item_selected)
	add_child(android_image_menu)


func _on_scan_button_pressed() -> void:
	if sambanova_api_key.strip_edges().is_empty():
		_show_api_key_dialog()
		return

	if OS.get_name() == "Android":
		if android_image_picker == null:
			_set_log("[color=red]Android image picker is unavailable in this build.[/color]")
			return
		_popup_android_image_menu()
	else:
		_pick_desktop_image()


func _popup_android_image_menu() -> void:
	if android_image_menu == null:
		return

	if OS.get_name() == "Android":
		var viewport_size := get_viewport().get_visible_rect().size
		android_image_menu.popup_centered(Vector2(viewport_size.x * 0.82, viewport_size.y * 0.24))
	else:
		android_image_menu.popup_centered()


func _on_android_image_menu_item_selected(id: int) -> void:
	android_image_picker.call("setOptions", {
		"image_height": MAX_UPLOAD_IMAGE_DIMENSION,
		"image_width": MAX_UPLOAD_IMAGE_DIMENSION,
		"keep_aspect": true,
		"image_quality": UPLOAD_JPEG_QUALITY,
		"image_format": "jpg",
		"auto_rotate_image": true
	})
	if id == 0:
		android_image_picker.call("getGalleryImage")
	else:
		android_image_picker.call("getCameraImage")


func _on_android_image_request_completed(images: Dictionary) -> void:
	for image_bytes: Variant in images.values():
		if image_bytes is PackedByteArray and not image_bytes.is_empty():
			_process_image_bytes(image_bytes)
			return
	_set_log("[color=red]No usable photo was returned.[/color]")


func _on_android_image_picker_error(message: String) -> void:
	_set_log("[color=red]Photo selection failed: " + message + "[/color]")


func _show_api_key_dialog() -> void:
	if api_key_dialog == null:
		api_key_dialog = ConfirmationDialog.new()
		api_key_dialog.title = "SambaNova API key"
		api_key_dialog.dialog_text = "Enter your SambaNova API key. It is saved only on this device."
		api_key_input = LineEdit.new()
		api_key_input.placeholder_text = "API key"
		api_key_input.secret = true
		api_key_dialog.add_child(api_key_input)
		api_key_dialog.confirmed.connect(_on_api_key_confirmed)
		add_child(api_key_dialog)
	var viewport_size := get_viewport().get_visible_rect().size
	if OS.get_name() == "Android":
		api_key_dialog.min_size = Vector2(viewport_size.x * 0.88, viewport_size.y * 0.34)
		api_key_dialog.popup_centered(Vector2(viewport_size.x * 0.88, viewport_size.y * 0.34))
	else:
		api_key_dialog.popup_centered_ratio(0.7)
	api_key_input.grab_focus()


func _on_api_key_confirmed() -> void:
	sambanova_api_key = api_key_input.text.strip_edges()
	if sambanova_api_key.is_empty():
		_set_log("[color=red]An API key is required to analyze photos.[/color]")
		return

	var cfg := ConfigFile.new()
	cfg.set_value(CONFIG_SECTION, CONFIG_KEY, sambanova_api_key)
	var err := cfg.save(CONFIG_PATH)
	if err != OK:
		sambanova_api_key = ""
		_set_log("[color=red]Could not save the API key on this device.[/color]")
		return
	_start_image_selection()


func _start_image_selection() -> void:
	if OS.get_name() == "Android":
		if android_image_picker == null:
			_set_log("[color=red]Android image picker is unavailable in this build.[/color]")
			return
		_popup_android_image_menu()
	else:
		_pick_desktop_image()


func _pick_desktop_image() -> void:
	if file_dialog != null:
		if OS.get_name() == "Android":
			var viewport_size := get_viewport().get_visible_rect().size
			file_dialog.min_size = Vector2(viewport_size.x * 0.92, viewport_size.y * 0.72)
			file_dialog.popup_centered_ratio(0.92)
		else:
			file_dialog.popup_centered_ratio(0.7)
	else:
		_set_log("[color=red]File dialog node is missing or not assigned.[/color]")


func _on_file_dialog_file_selected(path: String) -> void:
	send_photo_to_ai(path)


func send_photo_to_ai(file_path: String) -> void:
	current_image_source_path = file_path

	if not FileAccess.file_exists(file_path):
		_set_log("[color=red]Image file was not found.[/color]")
		return

	var bytes := FileAccess.get_file_as_bytes(file_path)
	if bytes.is_empty():
		_set_log("[color=red]Cannot read the selected image.[/color]")
		return

	var image := _decode_image(bytes)
	if image == null or image.is_empty():
		_set_log("[color=red]Unsupported image format. Use JPG, PNG, or WEBP.[/color]")
		return

	var longest_edge := maxi(image.get_width(), image.get_height())
	if longest_edge > MAX_UPLOAD_IMAGE_DIMENSION:
		var scale := float(MAX_UPLOAD_IMAGE_DIMENSION) / float(longest_edge)
		var target_size := Vector2i(
			maxi(1, roundi(image.get_width() * scale)),
			maxi(1, roundi(image.get_height() * scale))
		)
		image.resize(target_size.x, target_size.y, Image.INTERPOLATE_LANCZOS)

	var jpeg_bytes := image.save_jpg_to_buffer(float(UPLOAD_JPEG_QUALITY) / 100.0)
	_process_image_bytes(jpeg_bytes, image)


func _decode_image(bytes: PackedByteArray) -> Image:
	if bytes.size() < 4:
		return null

	var image := Image.new()
	var loaded := false

	var is_png := bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47
	var is_jpg := bytes[0] == 0xFF and bytes[1] == 0xD8
	var is_webp := (
		bytes.size() > 11
		and bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46
		and bytes[8] == 0x57 and bytes[9] == 0x45 and bytes[10] == 0x42 and bytes[11] == 0x50
	)

	if is_png:
		loaded = image.load_png_from_buffer(bytes) == OK
	elif is_jpg:
		loaded = image.load_jpg_from_buffer(bytes) == OK
	elif is_webp:
		loaded = image.load_webp_from_buffer(bytes) == OK

	return image if loaded else null


func _process_image_bytes(jpeg_bytes: PackedByteArray, preview_image: Image = null) -> void:
	if chat_log != null:
		chat_log.clear()

	current_image_base64 = Marshalls.raw_to_base64(jpeg_bytes)
	if preview_image == null:
		preview_image = Image.new()
		if preview_image.load_jpg_from_buffer(jpeg_bytes) != OK:
			preview_image = null
	_show_uploaded_image(preview_image)
	_set_log("[color=#2ecc71][b]System:[/b] Photo loaded. Sending image to AI Pipeline...[/color]")
	_request_sambanova_analysis()


func _show_uploaded_image(image: Image) -> void:
	if photo_preview == null:
		return

	photo_preview.clear()
	if image == null or image.is_empty():
		photo_preview.append_text("Uploaded image preview unavailable.")
		return

	current_preview_texture = ImageTexture.create_from_image(image)
	photo_preview.append_text("[center]")
	photo_preview.add_image(current_preview_texture, 320, 240)
	photo_preview.append_text("[/center]")


func _request_sambanova_analysis() -> void:
	if sambanova_api_key.strip_edges().is_empty():
		_show_api_key_dialog()
		return

	scan_button.disabled = true

	var prompt := """
Analyze this grassland image for an ecological dashboard. Return ONLY a single valid JSON object without markdown fences or additional text.
Schema:
{
	"health_score": 0,
	"status_text": "short condition description",
	"moisture": "estimated moisture level (e.g. Good, Moderate, Low)",
	"moisture_reason": "1 concise sentence explaining why",
	"fire_risk": "Low, Medium, or High",
	"fire_risk_reason": "1 concise sentence explaining why",
	"seed_vitality": "estimated vitality level (e.g. High, Moderate, Low)",
	"seed_vitality_reason": "1 concise sentence explaining why",
	"fault_reasons": "brief explanation of degradation factors or None"
}
"""

	var payload := {
		"model": "gemma-4-31B-it",
		"messages": [
			{
				"role": "user",
				"content": [
					{"type": "text", "text": prompt},
					{
						"type": "image_url",
						"image_url": {"url": "data:image/jpeg;base64," + current_image_base64}
					}
				]
			}
		],
		"temperature": 0.1
	}

	var url := "https://api.sambanova.ai/v1/chat/completions"
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + sambanova_api_key
	])

	var err := http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		scan_button.disabled = false
		_set_log("[color=red]HTTP request failed to initialize. Error code: " + str(err) + "[/color]")


func _on_ai_response_received(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	scan_button.disabled = false

	if result != HTTPRequest.RESULT_SUCCESS:
		_set_log("[color=red]Network error. Connection to AI Pipeline failed.[/color]")
		return

	var response_text := body.get_string_from_utf8()

	if response_code < 200 or response_code >= 300:
		_set_log("[color=red]API Error " + str(response_code) + ":[/color]\n" + response_text)
		return

	var parsed: Variant = JSON.parse_string(response_text)
	if not parsed is Dictionary:
		_set_log("[color=red]Failed to parse server JSON response.[/color]")
		return

	var response: Dictionary = parsed
	var choices: Array = response.get("choices", [])
	if choices.is_empty():
		_set_log("[color=red]API returned no analysis choices.[/color]")
		return

	var raw_content: String = str(choices[0].get("message", {}).get("content", "")).strip_edges()
	var clean_content := _strip_code_fences(raw_content)

	var analysis: Variant = JSON.parse_string(clean_content)
	if not analysis is Dictionary:
		_set_log("[color=red]AI output format invalid:[/color]\n" + raw_content)
		return

	load_dashboard_data(analysis, true)


func _strip_code_fences(text: String) -> String:
	var cleaned := text.strip_edges()
	if cleaned.begins_with("```"):
		var first_nl := cleaned.find("\n")
		if first_nl != -1:
			cleaned = cleaned.substr(first_nl + 1)
		if cleaned.ends_with("```"):
			cleaned = cleaned.left(cleaned.length() - 3)
	return cleaned.strip_edges()


func _format_metric(name: String, value: String) -> String:
	return "%s: %s" % [name, value]


func load_dashboard_data(data: Dictionary, animate: bool = true) -> void:
	var score: int = clampi(int(data.get("health_score", 0)), 0, 100)
	var status_text: String = str(data.get("status_text", "Unknown"))
	var moisture: String = str(data.get("moisture", "N/A"))
	var moisture_reason: String = str(data.get("moisture_reason", "N/A"))
	var fire_risk: String = str(data.get("fire_risk", "N/A"))
	var fire_risk_reason: String = str(data.get("fire_risk_reason", "N/A"))
	var seed_vitality: String = str(data.get("seed_vitality", "N/A"))
	var seed_vitality_reason: String = str(data.get("seed_vitality_reason", "N/A"))
	var fault_reasons: String = str(data.get("fault_reasons", "None"))

	if health_score_label != null:
		health_score_label.text = "[b]%d%%[/b]\n%s" % [score, status_text]

	if fault_reasons_label != null:
		fault_reasons_label.text = "[b]Issues Detected:[/b] " + fault_reasons

	moisture_label.text = _format_metric("Soil Moisture", moisture)
	fire_risk_label.text = _format_metric("Fire Risk", fire_risk)
	seed_vitality_label.text = _format_metric("Seed Vitality", seed_vitality)

	# Apply dynamic colors to cards based on values
	_apply_metric_colors(moisture, fire_risk, seed_vitality, animate)

	if animate:
		var result_msg := "[color=#2ecc71][b]--- AI Ecological Analysis ---[/b][/color]\n"
		result_msg += "[b]Health Score:[/b] %d%% (%s)\n" % [score, status_text]
		result_msg += "[b]Moisture (%s):[/b] %s\n" % [moisture, moisture_reason]
		result_msg += "[b]Fire Risk (%s):[/b] %s\n" % [fire_risk, fire_risk_reason]
		result_msg += "[b]Seed Vitality (%s):[/b] %s\n" % [seed_vitality, seed_vitality_reason]
		result_msg += "[b]Issues Detected:[/b] %s" % fault_reasons
		_set_log(result_msg)

		var bar_tween := create_tween()
		bar_tween.tween_property(health_bar, "value", float(score), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		health_bar.value = float(score)


func _apply_metric_colors(moisture: String, fire_risk: String, seed_vitality: String, animate: bool) -> void:
	# 1. Fire Risk Color: High -> Red, Medium -> Orange, Low -> Green
	var fire_color := Color.WHITE
	var fr_lower := fire_risk.to_lower()
	if "high" in fr_lower or "extreme" in fr_lower:
		fire_color = Color(0.95, 0.26, 0.21) # Vivid Red
	elif "medium" in fr_lower or "moderate" in fr_lower:
		fire_color = Color(1.0, 0.6, 0.0)    # Orange
	elif "low" in fr_lower:
		fire_color = Color(0.3, 0.8, 0.4)    # Soft Green

	# 2. Moisture Level Color: Good/High/Adequate -> Blue, Low/Dry -> Red
	var moisture_color := Color.WHITE
	var m_lower := moisture.to_lower()
	if "good" in m_lower or "high" in m_lower or "adequate" in m_lower or "optimal" in m_lower:
		moisture_color = Color(0.2, 0.6, 1.0) # Bright Blue
	elif "moderate" in m_lower or "medium" in m_lower:
		moisture_color = Color(0.3, 0.7, 0.9) # Cyan / Muted Blue
	elif "low" in m_lower or "dry" in m_lower:
		moisture_color = Color(0.95, 0.26, 0.21) # Red

	# 3. Seed Vitality Color: High/Good -> Green, Low -> Red
	var seed_color := Color.WHITE
	var sv_lower := seed_vitality.to_lower()
	if "high" in sv_lower or "good" in sv_lower or "excellent" in sv_lower:
		seed_color = Color(0.18, 0.8, 0.44) # Green
	elif "medium" in sv_lower or "moderate" in sv_lower:
		seed_color = Color(1.0, 0.75, 0.0) # Yellow/Gold
	elif "low" in sv_lower or "poor" in sv_lower:
		seed_color = Color(0.95, 0.26, 0.21) # Red

	# Animate color transitions
	_animate_card_color(fire_risk_box, fire_color, animate)
	_animate_card_color(moisture_box, moisture_color, animate)
	_animate_card_color(seed_vitality_box, seed_color, animate)


func _animate_card_color(card: PanelContainer, target_color: Color, animate: bool) -> void:
	if card == null:
		return

	if animate:
		var tween := create_tween()
		tween.tween_property(card, "modulate", target_color, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		card.modulate = target_color


func _set_log(message: String) -> void:
	if chat_log != null:
		chat_log.append_text(message + "\n")


# Window Control Handlers
func _on_close_button_pressed() -> void:
	get_tree().quit()


func _on_minimize_button_pressed() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


func _on_maximize_button_pressed() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
