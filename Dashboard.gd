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

@onready var photo_preview: PanelContainer = $MainContainer/PhotoFrame
@onready var photo_preview_texture: TextureRect = $MainContainer/PhotoFrame/FrameContent/PhotoTexture
@onready var photo_placeholder: Label = $MainContainer/PhotoFrame/FrameContent/PhotoPlaceholder
@onready var chat_log: RichTextLabel = $MainContainer/ChatContainer/ChatLog
@onready var http_request: HTTPRequest = $HTTPRequest
@onready var scan_button: Button = $ScanButton
@onready var file_dialog: FileDialog = $FileDialog
@onready var main_container: VBoxContainer = $MainContainer
@onready var status_card: PanelContainer = $MainContainer/StatusCard
@onready var metrics_grid: GridContainer = $MainContainer/MetricsGrid
@onready var chat_container: PanelContainer = $MainContainer/ChatContainer
@onready var app_title: Label = $MainContainer/Header/HeaderLayout/AppTitle
@onready var status_title: Label = $MainContainer/StatusCard/StatusLayout/StatusTitle
@onready var fault_title: Label = $MainContainer/StatusCard/StatusLayout/Fault_grass

const IMAGE_PICKER_PLUGIN := "GodotGetImage"
const MAX_UPLOAD_IMAGE_DIMENSION := 1024
const UPLOAD_JPEG_QUALITY := 80
const DIALOG_MODE_NONE := 0
const DIALOG_MODE_API_KEY := 1
const DIALOG_MODE_PHOTO_SOURCE := 2

# Optional custom window control button references (Assign node paths if using custom window buttons)
@onready var close_button: Button = get_node_or_null("CloseButton")
@onready var minimize_button: Button = get_node_or_null("MinimizeButton")
@onready var maximize_button: Button = get_node_or_null("MaximizeButton")

var sambanova_api_key: String = ""
var android_image_picker: Object
var api_key_dialog: ConfirmationDialog
var api_key_input: LineEdit
var mobile_dialog_overlay: Control
var mobile_dialog_title: Label
var mobile_dialog_message: Label
var mobile_dialog_input: LineEdit
var mobile_dialog_primary: Button
var mobile_dialog_secondary: Button
var mobile_dialog_cancel: Button
var mobile_dialog_mode: int = DIALOG_MODE_NONE

const CONFIG_PATH := "user://config.cfg"
const CONFIG_SECTION := "secrets"
const CONFIG_KEY := "sambanova_api_key"

var current_image_base64: String = ""
var current_preview_texture: Texture2D
var current_image_source_path: String = ""


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	_configure_photo_frame()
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


func _configure_photo_frame() -> void:
	photo_preview.clip_contents = true
	photo_preview_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo_preview_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	photo_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	photo_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	photo_placeholder.add_theme_color_override("font_color", Color(0.67, 0.79, 0.7))
	photo_placeholder.add_theme_font_size_override("font_size", 26)


func _configure_mobile_layout() -> void:
	var is_mobile := OS.get_name() == "Android" or get_viewport().get_visible_rect().size.x <= 1200.0
	if not is_mobile:
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var margin := clampf(viewport_size.x * 0.045, 28.0, 48.0)
	var scroll := ScrollContainer.new()
	scroll.name = "DashboardScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_bottom = -184.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	move_child(scroll, 1)

	var margins := MarginContainer.new()
	margins.add_theme_constant_override("margin_left", int(margin))
	margins.add_theme_constant_override("margin_right", int(margin))
	margins.add_theme_constant_override("margin_top", 32)
	margins.add_theme_constant_override("margin_bottom", 36)
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margins)
	main_container.reparent(margins, false)
	main_container.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	main_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main_container.add_theme_constant_override("separation", 22)

	main_container.move_child(photo_preview, chat_container.get_index())
	_add_mobile_section_heading("FIELD CONDITIONS", metrics_grid)
	_add_mobile_section_heading("PHOTO", photo_preview)
	_add_mobile_section_heading("LATEST UPDATE", chat_container)

	var header: PanelContainer = main_container.get_node("Header")
	header.custom_minimum_size = Vector2(0, 80)
	header.add_theme_stylebox_override("panel", _mobile_surface_style(
		Color(0.09, 0.15, 0.12), Color(0.16, 0.27, 0.2), 22, 22
	))

	app_title.text = "ECO SHIELD"
	app_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	app_title.add_theme_font_size_override("font_size", 36)
	app_title.add_theme_color_override("font_color", Color(0.91, 0.97, 0.93))
	var ui_font := app_title.get_theme_font("font")
	_create_mobile_dialog(viewport_size, margin, ui_font)

	if status_card != null:
		status_card.custom_minimum_size = Vector2(0, 330)
		status_card.add_theme_stylebox_override("panel", _mobile_surface_style(
			Color(0.09, 0.17, 0.13), Color(0.19, 0.34, 0.25), 28, 28
		))

	status_title.text = "ECOSYSTEM STATUS"
	status_title.add_theme_font_size_override("font_size", 28)
	status_title.add_theme_color_override("font_color", Color(0.67, 0.84, 0.72))

	if health_score_label != null:
		health_score_label.bbcode_enabled = true
		health_score_label.custom_minimum_size = Vector2(0, 88)
		health_score_label.custom_maximum_size = Vector2(-1, 110)
		health_score_label.add_theme_font_override("normal_font", ui_font)
		health_score_label.add_theme_font_override("bold_font", ui_font)
		health_score_label.add_theme_font_size_override("normal_font_size", 28)
		health_score_label.add_theme_font_size_override("bold_font_size", 58)
		health_score_label.add_theme_color_override("default_color", Color(0.96, 0.98, 0.96))

	if health_bar != null:
		health_bar.custom_minimum_size = Vector2(0, 16)
		health_bar.show_percentage = false
		health_bar.add_theme_stylebox_override("background", _mobile_surface_style(
			Color(0.16, 0.23, 0.19), Color(0.16, 0.23, 0.19), 12, 0
		))
		health_bar.add_theme_stylebox_override("fill", _mobile_surface_style(
			Color(0.18, 0.82, 0.49), Color(0.18, 0.82, 0.49), 12, 0
		))

	fault_title.text = "FIELD NOTES"
	fault_title.add_theme_font_size_override("font_size", 24)
	fault_title.add_theme_color_override("font_color", Color(0.67, 0.84, 0.72))

	if fault_reasons_label != null:
		fault_reasons_label.bbcode_enabled = true
		fault_reasons_label.custom_minimum_size = Vector2(0, 64)
		fault_reasons_label.custom_maximum_size = Vector2(-1, 84)
		fault_reasons_label.add_theme_font_override("normal_font", ui_font)
		fault_reasons_label.add_theme_font_override("bold_font", ui_font)
		fault_reasons_label.add_theme_font_size_override("normal_font_size", 26)
		fault_reasons_label.add_theme_font_size_override("bold_font_size", 26)
		fault_reasons_label.add_theme_color_override("default_color", Color(0.91, 0.95, 0.92))

	if metrics_grid != null:
		metrics_grid.columns = 3
		metrics_grid.add_theme_constant_override("h_separation", 14)
		metrics_grid.add_theme_constant_override("v_separation", 14)

	for card: PanelContainer in [moisture_box, fire_risk_box, seed_vitality_box]:
		card.custom_minimum_size = Vector2(0, 148)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _mobile_surface_style(
			Color(0.11, 0.21, 0.16), Color(0.18, 0.32, 0.23), 22, 18
		))

	for label: Label in [moisture_label, fire_risk_label, seed_vitality_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_override("font", ui_font)
		label.add_theme_font_size_override("font_size", 25)
		label.add_theme_color_override("font_color", Color(0.92, 0.97, 0.93))
		label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())

	if chat_container != null:
		chat_container.custom_minimum_size = Vector2(0, 150)
		chat_container.add_theme_stylebox_override("panel", _mobile_surface_style(
			Color(0.09, 0.15, 0.12), Color(0.16, 0.27, 0.2), 24, 22
		))

	if chat_log != null:
		chat_log.bbcode_enabled = true
		chat_log.custom_minimum_size = Vector2(0, 104)
		chat_log.custom_maximum_size = Vector2(-1, 300)
		chat_log.fit_content = true
		chat_log.scroll_active = true
		chat_log.add_theme_font_override("normal_font", ui_font)
		chat_log.add_theme_font_override("bold_font", ui_font)
		chat_log.add_theme_font_size_override("normal_font_size", 26)
		chat_log.add_theme_font_size_override("bold_font_size", 26)
		chat_log.add_theme_color_override("default_color", Color(0.91, 0.95, 0.92))
		chat_log.add_theme_stylebox_override("normal", StyleBoxEmpty.new())

	if photo_preview != null:
		var preview_height := clampf(viewport_size.y * 0.32, 430.0, 760.0)
		photo_preview.custom_minimum_size = Vector2(0, preview_height)
		photo_preview.custom_maximum_size = Vector2(-1, preview_height + 160.0)
		photo_preview.add_theme_stylebox_override("panel", _mobile_surface_style(
			Color(0.07, 0.12, 0.09), Color(0.16, 0.27, 0.2), 24, 18
		))
		photo_placeholder.add_theme_font_override("font", ui_font)
		photo_placeholder.add_theme_font_size_override("font_size", 26)
		photo_placeholder.add_theme_color_override("font_color", Color(0.67, 0.79, 0.7))
		photo_preview_texture.texture = null
		photo_placeholder.visible = true

	if scan_button != null:
		scan_button.text = "Scan a photo"
		scan_button.custom_minimum_size = Vector2(0, 120)
		scan_button.custom_maximum_size = Vector2(-1, 120)
		scan_button.anchor_left = 0.0
		scan_button.anchor_right = 1.0
		scan_button.anchor_top = 1.0
		scan_button.anchor_bottom = 1.0
		scan_button.offset_left = margin
		scan_button.offset_right = -margin
		scan_button.offset_top = -156.0
		scan_button.offset_bottom = -28.0
		scan_button.add_theme_font_size_override("font_size", 30)
		scan_button.add_theme_color_override("font_color", Color(0.04, 0.14, 0.09))
		scan_button.add_theme_color_override("font_hover_color", Color(0.04, 0.14, 0.09))
		scan_button.add_theme_stylebox_override("normal", _mobile_surface_style(
			Color(0.18, 0.84, 0.5), Color(0.18, 0.84, 0.5), 28, 24
		))
		scan_button.add_theme_stylebox_override("hover", _mobile_surface_style(
			Color(0.24, 0.9, 0.56), Color(0.24, 0.9, 0.56), 28, 24
		))
		scan_button.add_theme_stylebox_override("pressed", _mobile_surface_style(
			Color(0.12, 0.68, 0.39), Color(0.12, 0.68, 0.39), 28, 24
		))


func _add_mobile_section_heading(text: String, before: Control) -> void:
	var heading := Label.new()
	heading.name = text.replace(" ", "") + "Heading"
	heading.text = text
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", Color(0.67, 0.84, 0.72))
	heading.add_theme_font_override("font", app_title.get_theme_font("font"))
	main_container.add_child(heading)
	main_container.move_child(heading, before.get_index())


func _mobile_surface_style(background: Color, border: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_top = margin
	style.content_margin_right = margin
	style.content_margin_bottom = margin
	return style


func _create_mobile_dialog(viewport_size: Vector2, margin: float, ui_font: Font) -> void:
	mobile_dialog_overlay = Control.new()
	mobile_dialog_overlay.name = "MobileDialogOverlay"
	mobile_dialog_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mobile_dialog_overlay.z_index = 100
	mobile_dialog_overlay.visible = false
	mobile_dialog_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(mobile_dialog_overlay)

	var dim_background := ColorRect.new()
	dim_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_background.color = Color(0.015, 0.035, 0.025, 0.78)
	dim_background.mouse_filter = Control.MOUSE_FILTER_STOP
	mobile_dialog_overlay.add_child(dim_background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", int(margin))
	center.add_theme_constant_override("margin_right", int(margin))
	center.add_theme_constant_override("margin_top", 32)
	center.add_theme_constant_override("margin_bottom", 32)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_dialog_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(viewport_size.x - 2.0 * margin, 0)
	panel.add_theme_stylebox_override("panel", _mobile_surface_style(
		Color(0.075, 0.13, 0.095), Color(0.25, 0.48, 0.32), 30, 0
	))
	center.add_child(panel)

	var content_margins := MarginContainer.new()
	content_margins.add_theme_constant_override("margin_left", 32)
	content_margins.add_theme_constant_override("margin_right", 32)
	content_margins.add_theme_constant_override("margin_top", 34)
	content_margins.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(content_margins)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	content_margins.add_child(content)

	mobile_dialog_title = Label.new()
	mobile_dialog_title.add_theme_font_override("font", ui_font)
	mobile_dialog_title.add_theme_font_size_override("font_size", 36)
	mobile_dialog_title.add_theme_color_override("font_color", Color(0.94, 0.98, 0.95))
	mobile_dialog_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(mobile_dialog_title)

	mobile_dialog_message = Label.new()
	mobile_dialog_message.custom_minimum_size = Vector2(0, 76)
	mobile_dialog_message.add_theme_font_override("font", ui_font)
	mobile_dialog_message.add_theme_font_size_override("font_size", 27)
	mobile_dialog_message.add_theme_color_override("font_color", Color(0.75, 0.85, 0.78))
	mobile_dialog_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(mobile_dialog_message)

	mobile_dialog_input = LineEdit.new()
	mobile_dialog_input.custom_minimum_size = Vector2(0, 88)
	mobile_dialog_input.add_theme_font_override("font", ui_font)
	mobile_dialog_input.add_theme_font_size_override("font_size", 28)
	mobile_dialog_input.add_theme_color_override("font_color", Color(0.95, 0.98, 0.96))
	mobile_dialog_input.add_theme_color_override("font_placeholder_color", Color(0.57, 0.68, 0.6))
	mobile_dialog_input.add_theme_stylebox_override("normal", _mobile_surface_style(
		Color(0.035, 0.075, 0.05), Color(0.24, 0.4, 0.29), 18, 18
	))
	mobile_dialog_input.add_theme_stylebox_override("focus", _mobile_surface_style(
		Color(0.035, 0.075, 0.05), Color(0.28, 0.82, 0.48), 18, 18
	))
	mobile_dialog_input.placeholder_text = "SambaNova API key"
	mobile_dialog_input.secret = true
	content.add_child(mobile_dialog_input)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)

	mobile_dialog_primary = _create_mobile_dialog_button("Continue", true)
	mobile_dialog_primary.pressed.connect(_on_mobile_dialog_primary_pressed)
	actions.add_child(mobile_dialog_primary)

	mobile_dialog_secondary = _create_mobile_dialog_button("Cancel", false)
	mobile_dialog_secondary.pressed.connect(_on_mobile_dialog_secondary_pressed)
	actions.add_child(mobile_dialog_secondary)

	mobile_dialog_cancel = _create_mobile_dialog_button("Close", false)
	mobile_dialog_cancel.pressed.connect(_hide_mobile_dialog)
	actions.add_child(mobile_dialog_cancel)

	for button: Button in [mobile_dialog_primary, mobile_dialog_secondary, mobile_dialog_cancel]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 112)


func _create_mobile_dialog_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_override("font", app_title.get_theme_font("font"))
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", Color(0.04, 0.14, 0.09) if primary else Color(0.9, 0.96, 0.92))
	var normal_color := Color(0.18, 0.84, 0.5) if primary else Color(0.13, 0.21, 0.16)
	var hover_color := Color(0.24, 0.9, 0.56) if primary else Color(0.18, 0.28, 0.21)
	var pressed_color := Color(0.12, 0.68, 0.39) if primary else Color(0.1, 0.17, 0.13)
	button.add_theme_stylebox_override("normal", _mobile_surface_style(normal_color, normal_color, 18, 12))
	button.add_theme_stylebox_override("hover", _mobile_surface_style(hover_color, hover_color, 18, 12))
	button.add_theme_stylebox_override("pressed", _mobile_surface_style(pressed_color, pressed_color, 18, 12))
	return button


func _show_mobile_api_key_dialog() -> void:
	mobile_dialog_mode = DIALOG_MODE_API_KEY
	mobile_dialog_title.text = "Connect EcoShield"
	mobile_dialog_message.text = "Enter your SambaNova API key to analyze photos. It stays saved on this device."
	mobile_dialog_input.visible = true
	mobile_dialog_input.text = ""
	mobile_dialog_primary.text = "Save key"
	mobile_dialog_secondary.text = "Cancel"
	mobile_dialog_secondary.visible = true
	mobile_dialog_cancel.visible = false
	mobile_dialog_overlay.show()
	mobile_dialog_input.grab_focus()


func _show_mobile_photo_dialog() -> void:
	mobile_dialog_mode = DIALOG_MODE_PHOTO_SOURCE
	mobile_dialog_title.text = "Add a field photo"
	mobile_dialog_message.text = "Capture a new photo or choose an image from your gallery."
	mobile_dialog_input.visible = false
	mobile_dialog_primary.text = "Choose from gallery"
	mobile_dialog_secondary.text = "Take a photo"
	mobile_dialog_secondary.visible = true
	mobile_dialog_cancel.visible = true
	mobile_dialog_overlay.show()


func _hide_mobile_dialog() -> void:
	mobile_dialog_mode = DIALOG_MODE_NONE
	if mobile_dialog_overlay != null:
		mobile_dialog_overlay.hide()


func _on_mobile_dialog_primary_pressed() -> void:
	if mobile_dialog_mode == DIALOG_MODE_API_KEY:
		if mobile_dialog_input.text.strip_edges().is_empty():
			mobile_dialog_message.text = "Enter an API key to continue."
			return
		api_key_input = mobile_dialog_input
		_hide_mobile_dialog()
		_on_api_key_confirmed()
	elif mobile_dialog_mode == DIALOG_MODE_PHOTO_SOURCE:
		_hide_mobile_dialog()
		_on_android_image_menu_item_selected(0)


func _on_mobile_dialog_secondary_pressed() -> void:
	if mobile_dialog_mode == DIALOG_MODE_PHOTO_SOURCE:
		_hide_mobile_dialog()
		_on_android_image_menu_item_selected(1)
	else:
		_hide_mobile_dialog()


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
	if mobile_dialog_overlay == null:
		_set_log("[color=red]Photo source dialog is unavailable.[/color]")
		return

	_show_mobile_photo_dialog()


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
	var is_mobile := OS.get_name() == "Android" or get_viewport().get_visible_rect().size.x <= 1200.0
	if is_mobile and mobile_dialog_overlay != null:
		_show_mobile_api_key_dialog()
		return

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

	if image == null or image.is_empty():
		photo_preview_texture.texture = null
		photo_placeholder.text = "Uploaded image preview unavailable."
		photo_placeholder.visible = true
		return

	current_preview_texture = ImageTexture.create_from_image(image)
	photo_preview_texture.texture = current_preview_texture
	photo_placeholder.visible = false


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

	moisture_label.text = "SOIL MOISTURE\n" + moisture
	fire_risk_label.text = "FIRE RISK\n" + fire_risk
	seed_vitality_label.text = "SEED VITALITY\n" + seed_vitality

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
	var fire_color := Color(0.11, 0.21, 0.16)
	var fr_lower := fire_risk.to_lower()
	if "high" in fr_lower or "extreme" in fr_lower:
		fire_color = Color(0.34, 0.15, 0.14)
	elif "medium" in fr_lower or "moderate" in fr_lower:
		fire_color = Color(0.32, 0.24, 0.12)
	elif "low" in fr_lower:
		fire_color = Color(0.13, 0.29, 0.19)

	var moisture_color := Color(0.11, 0.21, 0.16)
	var m_lower := moisture.to_lower()
	if "good" in m_lower or "high" in m_lower or "adequate" in m_lower or "optimal" in m_lower:
		moisture_color = Color(0.13, 0.24, 0.31)
	elif "moderate" in m_lower or "medium" in m_lower:
		moisture_color = Color(0.13, 0.27, 0.29)
	elif "low" in m_lower or "dry" in m_lower:
		moisture_color = Color(0.34, 0.15, 0.14)

	var seed_color := Color(0.11, 0.21, 0.16)
	var sv_lower := seed_vitality.to_lower()
	if "high" in sv_lower or "good" in sv_lower or "excellent" in sv_lower:
		seed_color = Color(0.13, 0.29, 0.19)
	elif "medium" in sv_lower or "moderate" in sv_lower:
		seed_color = Color(0.32, 0.27, 0.12)
	elif "low" in sv_lower or "poor" in sv_lower:
		seed_color = Color(0.34, 0.15, 0.14)

	# Animate color transitions
	_animate_card_color(fire_risk_box, fire_color, animate)
	_animate_card_color(moisture_box, moisture_color, animate)
	_animate_card_color(seed_vitality_box, seed_color, animate)


func _animate_card_color(card: PanelContainer, target_color: Color, animate: bool) -> void:
	if card == null:
		return

	var panel_style := card.get_theme_stylebox("panel") as StyleBoxFlat
	if panel_style == null:
		return

	if animate:
		var tween := create_tween()
		tween.tween_property(panel_style, "bg_color", target_color, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		panel_style.bg_color = target_color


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
