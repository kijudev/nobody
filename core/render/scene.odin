package render

import "core:fmt"
import "core:math"

import "../sim"

SCALE :: 1.0 / sim.AU

CAMERA_FOVY :: 45.0
CAMERA_YAW :: 0.8
CAMERA_PITCH :: 0.6
CAMERA_DISTANCE :: 4.0
CAMERA_MIN_DISTANCE :: 0.01
CAMERA_MAX_DISTANCE :: 200.0
CAMERA_ORBIT_SPEED :: 0.005
CAMERA_ZOOM_FACTOR :: 0.9
CAMERA_MAX_PITCH :: 1.55

CLIP_NEAR_FACTOR :: 0.01
CLIP_FAR :: 1000.0

BACKGROUND_COLOR :: Color{10, 10, 10, 255}
GRID_COLOR :: Color{255, 255, 255, 12}
GRID_SLICES :: 64
GRID_SPACING :: 1.0
TEXT_COLOR :: Color{200, 200, 200, 255}
TEXT_DIM_COLOR :: Color{110, 110, 110, 255}
TRAIL_ALPHA :: 128
LABEL_SIZE :: 12
HUD_SIZE :: 16

// Tilt between the ICRF equator and the ecliptic at J2000 (IAU 2006).
ECLIPTIC_OBLIQUITY :: 84381.406 / 3600.0 * math.RAD_PER_DEG

// Bodies are drawn at true radius times body_scale, changed with the up/down arrows.
BODY_SCALE :: 64.0
BODY_SCALE_STEP :: 2.0
BODY_SCALE_MIN :: 1.0
BODY_SCALE_MAX :: 65536.0

// Stars ignore body_scale: the Sun is already huge and would swallow the inner planets.
STAR_SCALE :: 1.0

KIND_COLORS := [sim.Body_Kind]Color {
	.Star         = {253, 249, 0, 255},
	.Planet       = {102, 191, 255, 255},
	.Dwarf_Planet = {255, 161, 0, 255},
	.Moon         = {200, 200, 200, 255},
	.Small_Body   = {130, 130, 130, 255},
}

to_render_space :: proc(r: ^Renderer, p: sim.Vec3) -> Vec3 {
	d := p - r.origin
	y := d.y * r.tilt_cos + d.z * r.tilt_sin
	z := d.z * r.tilt_cos - d.y * r.tilt_sin
	return {f32(d.x * SCALE), f32(z * SCALE), f32(-y * SCALE)}
}

body_pos :: proc(s: ^sim.Simulation, i: int) -> sim.Vec3 {
	return {s.pos_x[i], s.pos_y[i], s.pos_z[i]}
}

frame_camera :: proc(r: ^Renderer) -> Camera {
	offset := Vec3 {
		math.cos(r.pitch) * math.sin(r.yaw),
		math.sin(r.pitch),
		math.cos(r.pitch) * math.cos(r.yaw),
	}

	return Camera {
		position = offset * r.distance,
		target = {},
		up = {0, 1, 0},
		fovy = CAMERA_FOVY,
		near = r.distance * CLIP_NEAR_FACTOR,
		far = CLIP_FAR,
	}
}

build_frame :: proc(
	r: ^Renderer,
	f: ^Frame,
	input: ^Input,
	s: ^sim.Simulation,
	history: ^sim.History,
) {
	frame_clear(f)
	f.clear_color = BACKGROUND_COLOR
	f.camera = frame_camera(r)

	add_grid(r, f)
	add_trails(r, f, s, history)
	add_bodies(r, f, s)
	add_labels(r, f, input, s)
}

add_grid :: proc(r: ^Renderer, f: ^Frame) {
	half := f64(GRID_SLICES / 2) * GRID_SPACING / SCALE
	step := GRID_SPACING / SCALE

	for i in 0 ..= GRID_SLICES {
		d := -half + f64(i) * step
		add_line(f, ecliptic(r, {d, -half}), ecliptic(r, {d, half}), GRID_COLOR)
		add_line(f, ecliptic(r, {-half, d}), ecliptic(r, {half, d}), GRID_COLOR)
	}
}

ecliptic :: proc(r: ^Renderer, p: [2]f64) -> Vec3 {
	return to_render_space(r, {p.x, p.y * r.tilt_cos, p.y * r.tilt_sin})
}

add_trails :: proc(r: ^Renderer, f: ^Frame, s: ^sim.Simulation, history: ^sim.History) {
	for k in 1 ..< history.count {
		prev := sim.history_row(history, k - 1)
		curr := sim.history_row(history, k)

		for i in 0 ..< s.count {
			if s.kind[i] == .Small_Body do continue

			color := KIND_COLORS[s.kind[i]]
			color.a = TRAIL_ALPHA
			add_line(f, to_render_space(r, prev[i]), to_render_space(r, curr[i]), color)
		}
	}
}

add_bodies :: proc(r: ^Renderer, f: ^Frame, s: ^sim.Simulation) {
	for i in 0 ..< s.count {
		scale := s.kind[i] == .Star ? STAR_SCALE : r.body_scale
		radius := f32(s.radius[i] * SCALE * scale)
		add_sphere(f, to_render_space(r, body_pos(s, i)), radius, KIND_COLORS[s.kind[i]])
	}
}

add_labels :: proc(r: ^Renderer, f: ^Frame, input: ^Input, s: ^sim.Simulation) {
	vp := view_projection(f.camera, input.screen.x / max(input.screen.y, 1))

	for i in 0 ..< s.count {
		if s.kind[i] == .Small_Body && i != r.follow do continue

		screen, ok := project(vp, input.screen, to_render_space(r, body_pos(s, i)))
		if !ok do continue

		add_text(f, screen + {6, -6}, LABEL_SIZE, TEXT_DIM_COLOR, s.label[i])
	}
}

add_hud :: proc(
	r: ^Renderer,
	f: ^Frame,
	input: ^Input,
	s: ^sim.Simulation,
	steps_per_frame: int,
	paused: bool,
) {
	date := sim.calendar_date(sim.julian_date(s))

	status := fmt.tprintf(
		"%d fps   %04d-%02d-%02d %02d:%02d TDB (+%.2f years)   steps/frame = %d   size x%.0f   following: %s%s",
		input.fps,
		date.year,
		date.month,
		date.day,
		date.hour,
		date.minute,
		s.time / sim.YEAR,
		steps_per_frame,
		r.body_scale,
		s.label[r.follow],
		paused ? "   [PAUSED]" : "",
	)

	add_text(f, {10, 10}, HUD_SIZE, TEXT_COLOR, status)
	add_text(
		f,
		{10, input.screen.y - 24},
		HUD_SIZE,
		TEXT_DIM_COLOR,
		"drag: orbit   wheel: zoom   [ ]: switch body   space: pause   +/-: speed   up/down: body size",
	)
}
