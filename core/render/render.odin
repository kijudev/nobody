package render

import "core:math"

import "../sim"

Renderer :: struct {
	backend:    Backend,
	frame:      Frame,
	yaw:        f32,
	pitch:      f32,
	distance:   f32,
	follow:     int,
	body_scale: f64,
	tilt_cos:   f64,
	tilt_sin:   f64,

	// Simulation-space position of the followed body. Everything is drawn relative
	// to it, subtracted in f64, so f32 render coordinates stay precise up close.
	origin:     sim.Vec3,
}

init :: proc(r: ^Renderer, title: cstring, width, height, target_fps: i32, tilt := 0.0) {
	r^ = Renderer {
		yaw        = CAMERA_YAW,
		pitch      = CAMERA_PITCH,
		distance   = CAMERA_DISTANCE,
		body_scale = BODY_SCALE,
		tilt_cos   = math.cos(tilt),
		tilt_sin   = math.sin(tilt),
	}

	backend_init(&r.backend, title, width, height, target_fps)
	frame_init(&r.frame)
}

destroy :: proc(r: ^Renderer) {
	frame_destroy(&r.frame)
	backend_destroy(&r.backend)
}

update :: proc(r: ^Renderer, input: ^Input, s: ^sim.Simulation) {
	if input.mouse_down != {} {
		r.yaw -= input.mouse_delta.x * CAMERA_ORBIT_SPEED
		r.pitch = clamp(
			r.pitch + input.mouse_delta.y * CAMERA_ORBIT_SPEED,
			-CAMERA_MAX_PITCH,
			CAMERA_MAX_PITCH,
		)
	}

	r.distance *= math.pow(f32(CAMERA_ZOOM_FACTOR), input.wheel)
	r.distance = clamp(r.distance, CAMERA_MIN_DISTANCE, CAMERA_MAX_DISTANCE)

	if .Up in input.pressed do r.body_scale = min(r.body_scale * BODY_SCALE_STEP, BODY_SCALE_MAX)
	if .Down in input.pressed do r.body_scale = max(r.body_scale / BODY_SCALE_STEP, BODY_SCALE_MIN)

	n := s.count
	if .Left_Bracket in input.pressed do r.follow = (r.follow + n - 1) % n
	if .Right_Bracket in input.pressed do r.follow = (r.follow + 1) % n

	r.origin = body_pos(s, r.follow)
}

draw :: proc(
	r: ^Renderer,
	input: ^Input,
	s: ^sim.Simulation,
	history: ^sim.History,
	steps_per_frame: int,
	paused: bool,
) {
	build_frame(r, &r.frame, input, s, history)
	add_hud(r, &r.frame, input, s, steps_per_frame, paused)
	backend_draw(&r.backend, &r.frame)
}
