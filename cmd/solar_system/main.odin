package main

import "../../core/render"
import "../../core/sim"
import "../../core/visual"
import "core:fmt"

// >------------------------------------------------------------------ Constants

// Written by cmd/fetch_bodies, relative to the project root.
BODY_DATA_FILE_PATH :: "data/bodies.json"

// Number of bodies to load from the file, -1 for all of them.
BODY_LIMIT :: 128

// Use radius-based GM estimates for bodies without a measured GM.
USE_GM_ESTIMATES :: true

WINDOW_WIDTH :: 1280
WINDOW_HEIGHT :: 720
TARGET_FPS :: 60

DT :: 600.0
STEPS_PER_FRAME :: 64
RECORD_EVERY :: 1
HISTORY_CAPACITY :: 2048

HUD_SIZE :: 16
HUD_TITLE_SIZE :: 20
HUD_LINE_HEIGHT :: 22
HUD_TITLE_GAP :: 6
HUD_MARGIN :: 12
HUD_PADDING :: 12
HUD_KEY_WIDTH :: 120
HUD_PANEL_WIDTH :: 350
HUD_PANEL_COLOR :: render.Color{20, 20, 24, 200}
HUD_ACCENT_COLOR :: render.Color{102, 191, 255, 255}

// >----------------------------------------------------------------------- Main

main :: proc() {
	s: sim.Simulation
	if err := sim.simulation_load_from_file(&s, BODY_DATA_FILE_PATH, BODY_LIMIT, USE_GM_ESTIMATES);
	   err != nil {
		fmt.eprintfln("failed to load %s: %v (run `just fetch` first)", BODY_DATA_FILE_PATH, err)
		return
	}

	defer sim.destroy(&s)

	n := s.count
	fmt.printfln("loaded %d bodies (%d massive)", n, s.massive)

	history: sim.History
	sim.history_init(&history, HISTORY_CAPACITY, n)
	defer sim.history_destroy(&history)

	renderer: render.Renderer
	render.renderer_init(&renderer, "Nobody", WINDOW_WIDTH, WINDOW_HEIGHT, TARGET_FPS)
	defer render.renderer_destroy(&renderer)

	view := visual.view_init()
	scene_config := visual.DEFAULT_SCENE_CONFIG

	steps_per_frame := STEPS_PER_FRAME
	dt := DT
	paused := false

	for !render.should_close(&renderer) {
		input := render.renderer_poll_input(&renderer)

		if .Space in input.pressed do paused = !paused
		if .Up in input.pressed do steps_per_frame = steps_per_frame * 2
		if .Down in input.pressed do steps_per_frame = max(steps_per_frame / 2, 1)
		if .Right in input.pressed do dt *= 2
		if .Left in input.pressed do dt = max(dt / 2, 1)

		if .Left_Bracket in input.pressed do visual.view_follow_prev(&view, &s)
		if .Right_Bracket in input.pressed do visual.view_follow_next(&view, &s)
		if .Equal in input.pressed do visual.view_grow_bodies(&view)
		if .Minus in input.pressed do visual.view_shrink_bodies(&view)
		if input.mouse_down != {} do visual.view_orbit(&view, input.mouse_delta)

		visual.view_zoom(&view, input.wheel)

		if !paused {
			for _ in 0 ..< steps_per_frame {
				sim.step_verlet(&s, dt)
				if s.iter % RECORD_EVERY == 0 {
					sim.history_record(&history, &s)
				}
			}
		}

		visual.view_update(&view, &s)

		frame := render.renderer_begin_frame(&renderer)
		visual.build_frame(&view, frame, &input, &s, &history, scene_config)
		add_hud(&view, frame, &input, &s, &scene_config, steps_per_frame, dt, paused)
		render.renderer_present(&renderer)

		free_all(context.temp_allocator)
	}
}

Hud_Row :: struct {
	key:   string,
	value: string,
}

add_hud :: proc(
	v: ^visual.View,
	f: ^render.Frame,
	input: ^render.Input,
	s: ^sim.Simulation,
	scene_config: ^visual.Scene_Config,
	steps_per_frame: int,
	dt: f64,
	paused: bool,
) {
	date := sim.calendar_date(sim.julian_date(s))
	days_per_second := f64(steps_per_frame) * dt * f64(input.fps) / sim.DAY

	status := []Hud_Row {
		{
			"date",
			fmt.tprintf(
				"%04d-%02d-%02d %02d:%02d TDB",
				date.year,
				date.month,
				date.day,
				date.hour,
				date.minute,
			),
		},
		{"elapsed", fmt.tprintf("%+.2f years", s.time / sim.YEAR)},
		{"rate", paused ? "paused" : fmt.tprintf("%.1f days/s", days_per_second)},
		{"following", s.info[v.follow].label},
		{"", ""},
		{"steps/frame", fmt.tprintf("%d", steps_per_frame)},
		{"dt", fmt.tprintf("%.0f s", dt)},
		{"body size", fmt.tprintf("x%.0f", v.body_scale)},
		{"fps", fmt.tprintf("%d", input.fps)},
	}

	controls := []Hud_Row {
		{"drag", "orbit"},
		{"wheel", "zoom"},
		{"[ / ]", "switch body"},
		{"space", "pause"},
		{"+ / -", "steps/frame"},
		{"left / right", "dt"},
		{"up / down", "body size"},
	}

	add_panel(f, {HUD_MARGIN, HUD_MARGIN}, "NOBODY", status, scene_config)

	controls_pos := render.Vec2 {
		HUD_MARGIN,
		input.screen.y - HUD_MARGIN - panel_height(len(controls)),
	}
	add_panel(f, controls_pos, "CONTROLS", controls, scene_config)
}

panel_height :: proc(rows: int) -> f32 {
	return 2 * HUD_PADDING + f32(rows + 1) * HUD_LINE_HEIGHT + HUD_TITLE_GAP
}

// Title on top, then rows with the key and value in aligned columns.
// A row with an empty key is a blank spacer.
add_panel :: proc(
	f: ^render.Frame,
	pos: render.Vec2,
	title: string,
	rows: []Hud_Row,
	scene_config: ^visual.Scene_Config,
) {
	render.frame_add_rect(f, pos, {HUD_PANEL_WIDTH, panel_height(len(rows))}, HUD_PANEL_COLOR)

	x := pos.x + HUD_PADDING
	y := pos.y + HUD_PADDING
	render.frame_add_text(f, {x, y}, HUD_TITLE_SIZE, HUD_ACCENT_COLOR, title)
	y += HUD_LINE_HEIGHT + HUD_TITLE_GAP

	for row in rows {
		if row.key != "" {
			render.frame_add_text(f, {x, y}, HUD_SIZE, scene_config.text_dim_color, row.key)
			render.frame_add_text(
				f,
				{x + HUD_KEY_WIDTH, y},
				HUD_SIZE,
				scene_config.text_color,
				row.value,
			)
		}
		y += HUD_LINE_HEIGHT
	}
}
