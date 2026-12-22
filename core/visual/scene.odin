package visual

import "../render"
import "../sim"

Scene_Config :: struct {
	background:     render.Color,
	text_color:     render.Color,
	text_dim_color: render.Color,
	kind_colors:    [sim.Body_Kind]render.Color,
	grid_color:     render.Color,
	grid_slices:    int,
	grid_spacing:   f64, // Simulation units.
	trail_alpha:    u8,
	trail_kinds:    bit_set[sim.Body_Kind],

	// The followed body is always labeled.
	label_kinds:    bit_set[sim.Body_Kind],
	label_size:     f32,
	label_offset:   render.Vec2,

	// Stars ignore body_scale: the Sun is already huge and would swallow the inner planets.
	star_scale:     f64,
}

DEFAULT_SCENE_CONFIG :: Scene_Config {
	background = {10, 10, 10, 255},
	text_color = {200, 200, 200, 255},
	text_dim_color = {110, 110, 110, 255},
	kind_colors = {
		.Star = {253, 249, 0, 255},
		.Planet = {102, 191, 255, 255},
		.Dwarf_Planet = {255, 161, 0, 255},
		.Moon = {200, 200, 200, 255},
		.Small_Body = {130, 130, 130, 255},
	},
	grid_color = {255, 255, 255, 12},
	grid_slices = 64,
	grid_spacing = sim.AU,
	trail_alpha = 128,
	trail_kinds = ~{.Small_Body},
	label_kinds = ~{.Small_Body},
	label_size = 12,
	label_offset = {6, -6},
	star_scale = 1.0,
}

build_frame :: proc(
	v: ^View,
	f: ^render.Frame,
	input: ^render.Input,
	s: ^sim.Simulation,
	history: ^sim.History,
	config := DEFAULT_SCENE_CONFIG,
) {
	f.clear_color = config.background
	f.camera = view_camera(v)

	add_grid(v, f, config)
	add_trails(v, f, s, history, config)
	add_bodies(v, f, s, config)
	add_labels(v, f, input, s, config)
}

add_grid :: proc(v: ^View, f: ^render.Frame, config := DEFAULT_SCENE_CONFIG) {
	half := f64(config.grid_slices / 2) * config.grid_spacing
	color := config.grid_color

	for i in 0 ..= config.grid_slices {
		d := -half + f64(i) * config.grid_spacing
		render.frame_add_line(f, ecliptic(v, {d, -half}), ecliptic(v, {d, half}), color)
		render.frame_add_line(f, ecliptic(v, {-half, d}), ecliptic(v, {half, d}), color)
	}
}

ecliptic :: proc(v: ^View, p: [2]f64) -> render.Vec3 {
	return to_render_space(v, {p.x, p.y * v.tilt_cos, p.y * v.tilt_sin})
}

add_trails :: proc(
	v: ^View,
	f: ^render.Frame,
	s: ^sim.Simulation,
	history: ^sim.History,
	config := DEFAULT_SCENE_CONFIG,
) {
	for k in 1 ..< history.count {
		prev := sim.history_row(history, k - 1)
		curr := sim.history_row(history, k)

		for i in 0 ..< s.count {
			kind := s.info[i].kind
			if kind not_in config.trail_kinds do continue

			color := config.kind_colors[kind]
			color.a = config.trail_alpha
			render.frame_add_line(
				f,
				to_render_space(v, prev[i]),
				to_render_space(v, curr[i]),
				color,
			)
		}
	}
}

add_bodies :: proc(
	v: ^View,
	f: ^render.Frame,
	s: ^sim.Simulation,
	config := DEFAULT_SCENE_CONFIG,
) {
	for i in 0 ..< s.count {
		info := s.info[i]
		scale := info.kind == .Star ? config.star_scale : v.body_scale
		radius := f32(info.radius * v.config.scale * scale)
		render.frame_add_sphere(
			f,
			to_render_space(v, sim.body_pos(s, i)),
			radius,
			config.kind_colors[info.kind],
		)
	}
}

add_labels :: proc(
	v: ^View,
	f: ^render.Frame,
	input: ^render.Input,
	s: ^sim.Simulation,
	config := DEFAULT_SCENE_CONFIG,
) {
	vp := render.camera_view_projection(f.camera, input.screen.x / max(input.screen.y, 1))

	for i in 0 ..< s.count {
		info := s.info[i]
		if info.kind not_in config.label_kinds && i != v.follow do continue

		screen, ok := render.project(vp, input.screen, to_render_space(v, sim.body_pos(s, i)))
		if !ok do continue

		render.frame_add_text(
			f,
			screen + config.label_offset,
			config.label_size,
			config.text_dim_color,
			info.label,
		)
	}
}
