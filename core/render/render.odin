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

// Near plane follows the zoom so the followed body is never clipped; far plane covers the whole system.
CLIP_NEAR_FACTOR :: 0.01
CLIP_FAR :: 1000.0

// vendor:raylib/rlgl links a bundled libraylib.a that the Nix Odin package doesn't ship,
// so bind the one rlgl call we need against the system raylib instead.
foreign import raylib "system:raylib"
@(default_calling_convention = "c")
foreign raylib {
	rlSetClipPlanes :: proc(near, far: f64) ---
}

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

// Tilt between the ICRF equator and the ecliptic at J2000 (IAU 2006).
ECLIPTIC_OBLIQUITY :: 84381.406 / 3600.0 * math.RAD_PER_DEG

// Bodies are drawn at true radius times body_scale, changed with the up/down arrows.
BODY_SCALE :: 64.0
BODY_SCALE_STEP :: 2.0
BODY_SCALE_MIN :: 1.0
BODY_SCALE_MAX :: 65536.0

// Stars ignore body_scale: the Sun is already huge and would swallow the inner planets.
STAR_SCALE :: 1.0

KIND_COLORS := [sim.Body_Kind]rl.Color {
	.Star         = rl.YELLOW,
	.Planet       = rl.SKYBLUE,
	.Dwarf_Planet = rl.ORANGE,
	.Moon         = rl.LIGHTGRAY,
	.Small_Body   = rl.GRAY,
}

Renderer :: struct {
	camera:   rl.Camera3D,
	yaw:      f32,
	pitch:    f32,
	distance: f32,
	follow:     int,
	sphere:     rl.Model,
	body_scale: f64,
	tilt_cos:   f64,
	tilt_sin:   f64,
}

init :: proc(r: ^Renderer, tilt := 0.0) {
	r^ = Renderer {
		camera = {up = {0, 1, 0}, fovy = CAMERA_FOVY, projection = .PERSPECTIVE},
		yaw = CAMERA_YAW,
		pitch = CAMERA_PITCH,
		distance = CAMERA_DISTANCE,
		body_scale = BODY_SCALE,
		sphere = rl.LoadModelFromMesh(rl.GenMeshSphere(1, SPHERE_RINGS, SPHERE_SLICES)),
		tilt_cos = math.cos(tilt),
		tilt_sin = math.sin(tilt),
	}
}

destroy :: proc(r: ^Renderer) {
	rl.UnloadModel(r.sphere)
}

to_render_space :: proc(r: ^Renderer, p: sim.Vec3) -> rl.Vector3 {
	y := p.y * r.tilt_cos + p.z * r.tilt_sin
	z := p.z * r.tilt_cos - p.y * r.tilt_sin
	return {f32(p.x * SCALE), f32(z * SCALE), f32(-y * SCALE)}
}

body_render_pos :: proc(r: ^Renderer, s: ^sim.Simulation, i: int) -> rl.Vector3 {
	return to_render_space(r, {s.pos_x[i], s.pos_y[i], s.pos_z[i]})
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

	if rl.IsKeyPressed(.UP) do r.body_scale = min(r.body_scale * BODY_SCALE_STEP, BODY_SCALE_MAX)
	if rl.IsKeyPressed(.DOWN) do r.body_scale = max(r.body_scale / BODY_SCALE_STEP, BODY_SCALE_MIN)

	n := s.count
	if rl.IsKeyPressed(.LEFT_BRACKET) do r.follow = (r.follow + n - 1) % n
	if rl.IsKeyPressed(.RIGHT_BRACKET) do r.follow = (r.follow + 1) % n

	offset := rl.Vector3 {
		math.cos(r.pitch) * math.sin(r.yaw),
		math.sin(r.pitch),
		math.cos(r.pitch) * math.cos(r.yaw),
	}

	r.camera.target = body_render_pos(r, s, r.follow)
	r.camera.position = r.camera.target + offset * r.distance
}

draw_grid :: proc() {
	half := f32(GRID_SLICES / 2) * GRID_SPACING

	for i in 0 ..= GRID_SLICES {
		d := -half + f32(i) * GRID_SPACING
		rl.DrawLine3D({d, 0, -half}, {d, 0, half}, GRID_COLOR)
		rl.DrawLine3D({-half, 0, d}, {half, 0, d}, GRID_COLOR)
	}
}

draw :: proc(r: ^Renderer, s: ^sim.Simulation, history: ^sim.History) {
	rl.ClearBackground(BACKGROUND_COLOR)

	rlSetClipPlanes(f64(r.distance) * CLIP_NEAR_FACTOR, CLIP_FAR)
	rl.BeginMode3D(r.camera)
	draw_grid()
	draw_trails(r, s, history)
	draw_bodies(r, s)
	rl.EndMode3D()

	draw_labels(r, s)
}

draw_trails :: proc(r: ^Renderer, s: ^sim.Simulation, history: ^sim.History) {
	for k in 1 ..< history.count {
		prev := sim.history_row(history, k - 1)
		curr := sim.history_row(history, k)

		for i in 0 ..< s.count {
			if s.kind[i] == .Small_Body do continue

			color := rl.ColorAlpha(KIND_COLORS[s.kind[i]], TRAIL_ALPHA)
			rl.DrawLine3D(to_render_space(r, prev[i]), to_render_space(r, curr[i]), color)
		}
	}
}

draw_bodies :: proc(r: ^Renderer, s: ^sim.Simulation) {
	for i in 0 ..< s.count {
		scale := s.kind[i] == .Star ? STAR_SCALE : r.body_scale
		size := f32(s.radius[i] * SCALE * scale)
		rl.DrawModel(r.sphere, body_render_pos(r, s, i), size, KIND_COLORS[s.kind[i]])
	}
}

draw_labels :: proc(r: ^Renderer, s: ^sim.Simulation) {
	forward := r.camera.target - r.camera.position

	for i in 0 ..< s.count {
		if s.kind[i] == .Small_Body && i != r.follow do continue

		pos := body_render_pos(r, s, i)
		if rl.Vector3DotProduct(forward, pos - r.camera.position) <= 0 do continue

		screen := rl.GetWorldToScreen(pos, r.camera)
		label := strings.clone_to_cstring(s.label[i], context.temp_allocator)
		rl.DrawText(label, i32(screen.x) + 6, i32(screen.y) - 6, LABEL_SIZE, TEXT_DIM_COLOR)
	}
}

draw_hud :: proc(r: ^Renderer, s: ^sim.Simulation, steps_per_frame: int, paused: bool) {
	date := sim.calendar_date(sim.julian_date(s))

	status := fmt.ctprintf(
		"%d fps   %04d-%02d-%02d %02d:%02d TDB (+%.2f years)   steps/frame = %d   size x%.0f   following: %s%s",
		rl.GetFPS(),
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

	rl.DrawText(status, 10, 10, HUD_SIZE, TEXT_COLOR)
	rl.DrawText(
		"drag: orbit   wheel: zoom   [ ]: switch body   space: pause   +/-: speed   up/down: body size",
		10,
		rl.GetScreenHeight() - 24,
		HUD_SIZE,
		TEXT_DIM_COLOR,
	)
}
