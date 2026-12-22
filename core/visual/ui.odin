package visual

import "../render"
import "core:fmt"

Ui_Config :: struct {
	font_regular_path:  string,
	font_semibold_path: string,
	text_size:          int,
	title_size:         int,
	label_size:         int,
	text_color:         render.Color,
	key_color:          render.Color,
	accent_color:       render.Color,
	panel_color:        render.Color,
	line_gap:           f32,
	title_gap:          f32,
	column_gap:         f32,
	margin:             f32,
	padding:            f32,
	min_panel_width:    f32,
}

DEFAULT_UI_CONFIG :: Ui_Config {
	font_regular_path  = "assets/fonts/IBMPlexMono-Regular.ttf",
	font_semibold_path = "assets/fonts/IBMPlexMono-SemiBold.ttf",
	text_size          = 16,
	title_size         = 20,
	label_size         = 16,
	text_color         = {200, 200, 200, 255},
	key_color          = {110, 110, 110, 255},
	accent_color       = {102, 191, 255, 255},
	panel_color        = {20, 20, 24, 200},
	line_gap           = 6,
	title_gap          = 6,
	column_gap         = 16,
	margin             = 12,
	padding            = 12,
	min_panel_width    = 300,
}

Fonts :: struct {
	text:  render.Font,
	title: render.Font,
	label: render.Font,
}

Ui :: struct {
	config:   Ui_Config,
	renderer: ^render.Renderer,
	fonts:    Fonts,
}

ui_init :: proc(r: ^render.Renderer, config := DEFAULT_UI_CONFIG) -> Ui {
	load :: proc(r: ^render.Renderer, path: string, size: int) -> render.Font {
		font, ok := render.renderer_load_font(r, path, size)
		if !ok do fmt.eprintfln("failed to load %s, using the default font", path)
		return font
	}

	return Ui {
		config = config,
		renderer = r,
		fonts = {
			text = load(r, config.font_regular_path, config.text_size),
			title = load(r, config.font_semibold_path, config.title_size),
			label = load(r, config.font_regular_path, config.label_size),
		},
	}
}

Panel_Row :: struct {
	key:   string,
	value: string,
}

Panel_Anchor :: enum u8 {
	Top_Left,
	Bottom_Left,
}

Panel :: struct {
	title:  string,
	rows:   []Panel_Row,
	anchor: Panel_Anchor,
}

ui_add_panels :: proc(ui: ^Ui, f: ^render.Frame, screen: render.Vec2, panels: []Panel) {
	c := &ui.config
	r := ui.renderer

	line_height := render.renderer_font_size(r, ui.fonts.text) + c.line_gap
	title_height := render.renderer_font_size(r, ui.fonts.title) + c.title_gap

	key_width, value_width, title_width: f32
	for panel in panels {
		title_width = max(
			title_width,
			render.renderer_measure_text(r, ui.fonts.title, panel.title).x,
		)
		for row in panel.rows {
			key_width = max(key_width, render.renderer_measure_text(r, ui.fonts.text, row.key).x)
			value_width = max(
				value_width,
				render.renderer_measure_text(r, ui.fonts.text, row.value).x,
			)
		}
	}

	content_width := max(title_width, key_width + c.column_gap + value_width)
	width := max(content_width + 2 * c.padding, c.min_panel_width)

	top := c.margin
	bottom := screen.y - c.margin

	for panel in panels {
		height := title_height + f32(len(panel.rows)) * line_height - c.line_gap + 2 * c.padding

		pos: render.Vec2
		switch panel.anchor {
		case .Top_Left:
			pos = {c.margin, top}
			top += height + c.margin
		case .Bottom_Left:
			bottom -= height
			pos = {c.margin, bottom}
			bottom -= c.margin
		}

		render.frame_add_rect(f, pos, {width, height}, c.panel_color)

		x := pos.x + c.padding
		y := pos.y + c.padding
		render.frame_add_text(f, {x, y}, ui.fonts.title, c.accent_color, panel.title)
		y += title_height

		value_x := x + key_width + c.column_gap
		for row in panel.rows {
			if row.key != "" {
				render.frame_add_text(f, {x, y}, ui.fonts.text, c.key_color, row.key)
				render.frame_add_text(f, {value_x, y}, ui.fonts.text, c.text_color, row.value)
			}
			y += line_height
		}
	}
}
