package render

import "core:fmt"
import "core:math"
import "core:strings"
import rl "vendor:raylib"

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

BACKGROUND_COLOR :: rl.Color{10, 10, 10, 255}
GRID_COLOR :: rl.Color{255, 255, 255, 12}
GRID_SLICES :: 64
GRID_SPACING :: 1.0
TEXT_COLOR :: rl.Color{200, 200, 200, 255}
TEXT_DIM_COLOR :: rl.Color{110, 110, 110, 255}
TRAIL_ALPHA :: 0.5
LABEL_SIZE :: 12
HUD_SIZE :: 16
SPHERE_RINGS :: 48
SPHERE_SLICES :: 48

Renderer :: struct {
	camera:   rl.Camera3D,
	yaw:      f32,
	pitch:    f32,
	distance: f32,
	follow:   int,

	// Visual properties per body, indexed like the simulation bodies:
	radii:    []f32,
	colors:   []rl.Color,
}

init :: proc(r: ^Renderer, radii: []f32, colors: []rl.Color) {
	r^ = Renderer {
		camera = {up = {0, 1, 0}, fovy = CAMERA_FOVY, projection = .PERSPECTIVE},
		yaw = CAMERA_YAW,
		pitch = CAMERA_PITCH,
		distance = CAMERA_DISTANCE,
		radii = radii,
		colors = colors,
	}
}

// The simulation is Z-up, raylib is Y-up.
to_render_space :: proc(p: sim.Vec3) -> rl.Vector3 {
	return {f32(p.x * SCALE), f32(p.z * SCALE), f32(-p.y * SCALE)}
}

body_render_pos :: proc(s: ^sim.Simulation, i: int) -> rl.Vector3 {
	return to_render_space({s.pos_x[i], s.pos_y[i], s.pos_z[i]})
}

update_camera :: proc(r: ^Renderer, s: ^sim.Simulation) {
	if rl.IsMouseButtonDown(.LEFT) || rl.IsMouseButtonDown(.RIGHT) {
		delta := rl.GetMouseDelta()
		r.yaw -= delta.x * CAMERA_ORBIT_SPEED
		r.pitch = clamp(
			r.pitch + delta.y * CAMERA_ORBIT_SPEED,
			-CAMERA_MAX_PITCH,
			CAMERA_MAX_PITCH,
		)
	}

	r.distance *= math.pow(f32(CAMERA_ZOOM_FACTOR), rl.GetMouseWheelMove())
	r.distance = clamp(r.distance, CAMERA_MIN_DISTANCE, CAMERA_MAX_DISTANCE)

	n := len(s.labels)
	if rl.IsKeyPressed(.LEFT_BRACKET) do r.follow = (r.follow + n - 1) % n
	if rl.IsKeyPressed(.RIGHT_BRACKET) do r.follow = (r.follow + 1) % n

	offset := rl.Vector3 {
		math.cos(r.pitch) * math.sin(r.yaw),
		math.sin(r.pitch),
		math.cos(r.pitch) * math.cos(r.yaw),
	}

	r.camera.target = body_render_pos(s, r.follow)
	r.camera.position = r.camera.target + offset * r.distance
}

// Draws a flat grid on the ecliptic plane, like rl.DrawGrid but with a custom color.
draw_grid :: proc() {
	half := f32(GRID_SLICES / 2) * GRID_SPACING

	for i in 0 ..= GRID_SLICES {
		d := -half + f32(i) * GRID_SPACING
		rl.DrawLine3D({d, 0, -half}, {d, 0, half}, GRID_COLOR)
		rl.DrawLine3D({-half, 0, d}, {half, 0, d}, GRID_COLOR)
	}
}

draw :: proc(r: ^Renderer, s: ^sim.Simulation, history: ^sim.History) {
	n := len(s.labels)

	rl.ClearBackground(BACKGROUND_COLOR)
	rl.BeginMode3D(r.camera)
	draw_grid()

	for k in 1 ..< history.time_capacity {
		prev := (history.head + k - 1) % history.time_capacity
		curr := (history.head + k) % history.time_capacity

		if history.generations[prev] == 0 do continue

		for i in 0 ..< n {
			a := to_render_space(history.positions[prev][i])
			b := to_render_space(history.positions[curr][i])
			rl.DrawLine3D(a, b, rl.ColorAlpha(r.colors[i], TRAIL_ALPHA))
		}
	}

	for i in 0 ..< n {
		rl.DrawSphereEx(
			body_render_pos(s, i),
			r.radii[i],
			SPHERE_RINGS,
			SPHERE_SLICES,
			r.colors[i],
		)
	}

	rl.EndMode3D()

	forward := r.camera.target - r.camera.position

	for i in 0 ..< n {
		p := body_render_pos(s, i)
		if rl.Vector3DotProduct(forward, p - r.camera.position) <= 0 do continue

		screen := rl.GetWorldToScreen(p, r.camera)
		label := strings.clone_to_cstring(s.labels[i], context.temp_allocator)
		rl.DrawText(label, i32(screen.x) + 6, i32(screen.y) - 6, LABEL_SIZE, TEXT_DIM_COLOR)
	}
}

draw_hud :: proc(r: ^Renderer, s: ^sim.Simulation, steps_per_frame: int, paused: bool) {
	status := fmt.ctprintf(
		"%d fps   t = %.2f years   steps/frame = %d   following: %s%s",
		rl.GetFPS(),
		s.time / sim.YEAR,
		steps_per_frame,
		s.labels[r.follow],
		paused ? "   [PAUSED]" : "",
	)

	rl.DrawText(status, 10, 10, HUD_SIZE, TEXT_COLOR)
	rl.DrawText(
		"drag: orbit   wheel: zoom   [ ]: switch body   space: pause   +/-: speed",
		10,
		rl.GetScreenHeight() - 24,
		HUD_SIZE,
		TEXT_DIM_COLOR,
	)
}
