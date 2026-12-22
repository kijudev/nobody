package visual

import "../render"
import "../sim"
import "core:math"

// Tilt between the ICRF equator and the ecliptic at J2000 (IAU 2006).
ECLIPTIC_OBLIQUITY :: 84381.406 / 3600.0 * math.RAD_PER_DEG

View_Config :: struct {
	// Render units per simulation unit.
	scale:            f64,

	// Rotation from simulation space into the displayed reference plane.
	tilt:             f64,
	fovy:             f32,
	yaw:              f32,
	pitch:            f32,
	max_pitch:        f32,
	distance:         f32,
	min_distance:     f32,
	max_distance:     f32,
	orbit_speed:      f32,
	zoom_factor:      f32,
	clip_near_factor: f32,
	clip_far:         f32,

	// Bodies are drawn at true radius times body_scale, changed with the up/down arrows.
	body_scale:       f64,
	body_scale_step:  f64,
	body_scale_min:   f64,
	body_scale_max:   f64,
}

DEFAULT_VIEW_CONFIG :: View_Config {
	scale            = 1.0 / sim.AU,
	tilt             = ECLIPTIC_OBLIQUITY,
	fovy             = 45.0,
	yaw              = 0.8,
	pitch            = 0.6,
	max_pitch        = 1.55,
	distance         = 4.0,
	min_distance     = 0.01,
	max_distance     = 200.0,
	orbit_speed      = 0.005,
	zoom_factor      = 0.9,
	clip_near_factor = 0.01,
	clip_far         = 1000.0,
	body_scale       = 64.0,
	body_scale_step  = 2.0,
	body_scale_min   = 1.0,
	body_scale_max   = 65536.0,
}

View :: struct {
	config:     View_Config,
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

view_init :: proc(config := DEFAULT_VIEW_CONFIG) -> View {
	return View {
		config = config,
		yaw = config.yaw,
		pitch = config.pitch,
		distance = config.distance,
		body_scale = config.body_scale,
		tilt_cos = math.cos(config.tilt),
		tilt_sin = math.sin(config.tilt),
	}
}

// Re-centres on the followed body. Call every frame, after stepping the simulation.
view_update :: proc(v: ^View, s: ^sim.Simulation) {
	v.origin = sim.body_pos(s, v.follow)
}

view_orbit :: proc(v: ^View, delta: [2]f32) {
	c := &v.config
	v.yaw -= delta.x * c.orbit_speed
	v.pitch = clamp(v.pitch + delta.y * c.orbit_speed, -c.max_pitch, c.max_pitch)
}

// Zooms in for positive steps and out for negative ones, e.g. mouse wheel movement.
view_zoom :: proc(v: ^View, steps: f32) {
	c := &v.config
	v.distance = clamp(v.distance * math.pow(c.zoom_factor, steps), c.min_distance, c.max_distance)
}

view_follow_next :: proc(v: ^View, s: ^sim.Simulation) {
	v.follow = (v.follow + 1) % s.count
}

view_follow_prev :: proc(v: ^View, s: ^sim.Simulation) {
	v.follow = (v.follow + s.count - 1) % s.count
}

view_grow_bodies :: proc(v: ^View) {
	v.body_scale = min(v.body_scale * v.config.body_scale_step, v.config.body_scale_max)
}

view_shrink_bodies :: proc(v: ^View) {
	v.body_scale = max(v.body_scale / v.config.body_scale_step, v.config.body_scale_min)
}

to_render_space :: proc(v: ^View, p: sim.Vec3) -> render.Vec3 {
	d := p - v.origin
	y := d.y * v.tilt_cos + d.z * v.tilt_sin
	z := d.z * v.tilt_cos - d.y * v.tilt_sin
	scale := v.config.scale
	return {f32(d.x * scale), f32(z * scale), f32(-y * scale)}
}

view_camera :: proc(v: ^View) -> render.Camera {
	offset := render.Vec3 {
		math.cos(v.pitch) * math.sin(v.yaw),
		math.sin(v.pitch),
		math.cos(v.pitch) * math.cos(v.yaw),
	}

	return render.Camera {
		position = offset * v.distance,
		target = {},
		up = {0, 1, 0},
		fovy = v.config.fovy,
		near = v.distance * v.config.clip_near_factor,
		far = v.config.clip_far,
	}
}
