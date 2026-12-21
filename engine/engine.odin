package engine

import "core:fmt"
import "core:math"
import "core:mem"
import "core:strings"
import rl "vendor:raylib"

// >------------------------------------------------------------------ Constants

AU :: 149597870.7
DAY :: 86400.0
YEAR :: 365.25 * DAY
EPS2 :: 1e-10
N :: 10

GM_SUN :: 132712440041.279419
GM_MERCURY :: 22031.868551
GM_VENUS :: 324858.592
GM_EARTH :: 398600.435507
GM_MOON :: 4902.800118
GM_MARS :: 42828.375816
GM_JUPITER :: 126712764.1
GM_SATURN :: 37940584.8418
GM_URANUS :: 5794556.4
GM_NEPTUNE :: 6836527.10058

DIST_MERCURY :: 0.387098 * AU
DIST_VENUS :: 0.723332 * AU
DIST_EARTH :: 1.0 * AU
DIST_MOON :: 0.00257 * AU
DIST_MARS :: 1.523679 * AU
DIST_JUPITER :: 5.20260 * AU
DIST_SATURN :: 9.5549 * AU
DIST_URANUS :: 19.2184 * AU
DIST_NEPTUNE :: 30.07 * AU

// >----------------------------------------------------------------- Simulation

Vec3 :: [3]f64

Simulation :: struct {
	// Simulation:
	pos_x:  []f64,
	pos_y:  []f64,
	pos_z:  []f64,
	vel_x:  []f64,
	vel_y:  []f64,
	vel_z:  []f64,
	acc_x:  []f64,
	acc_y:  []f64,
	acc_z:  []f64,
	gm:     []f64,

	// Utils:
	labels: []string,

	// Time:
	time:   f64,
	iter:   int,
}

simulation_init :: proc(sim: ^Simulation, capacity: int, allocator := context.allocator) {
	sim.pos_x = make([]f64, capacity, allocator)
	sim.pos_y = make([]f64, capacity, allocator)
	sim.pos_z = make([]f64, capacity, allocator)

	sim.vel_x = make([]f64, capacity, allocator)
	sim.vel_y = make([]f64, capacity, allocator)
	sim.vel_z = make([]f64, capacity, allocator)

	sim.acc_x = make([]f64, capacity, allocator)
	sim.acc_y = make([]f64, capacity, allocator)
	sim.acc_z = make([]f64, capacity, allocator)

	sim.gm = make([]f64, capacity, allocator)

	sim.labels = make([]string, capacity, allocator)
}

simulation_destroy :: proc(sim: ^Simulation, allocator := context.allocator) {
	delete(sim.pos_x, allocator)
	delete(sim.pos_y, allocator)
	delete(sim.pos_z, allocator)

	delete(sim.vel_x, allocator)
	delete(sim.vel_y, allocator)
	delete(sim.vel_z, allocator)

	delete(sim.acc_x, allocator)
	delete(sim.acc_y, allocator)
	delete(sim.acc_z, allocator)

	delete(sim.gm, allocator)

	delete(sim.labels, allocator)
}

simulation_set_circular_orbit :: proc(
	sim: ^Simulation,
	body: int,
	center: int,
	r: f64,
	angle: f64,
) {
	gm := sim.gm[body] + sim.gm[center]

	vel := math.sqrt(gm / r)
	cos := math.cos(angle)
	sin := math.sin(angle)

	sim.pos_x[body] = sim.pos_x[center] + (r * cos)
	sim.pos_y[body] = sim.pos_y[center] + (r * sin)
	sim.pos_z[body] = sim.pos_z[center]

	sim.vel_x[body] = sim.vel_x[center] - (vel * sin)
	sim.vel_y[body] = sim.vel_y[center] + (vel * cos)
	sim.vel_z[body] = sim.vel_z[center]
}

simulation_init_solar_system :: proc(sim: ^Simulation) {
	n := N

	sim.labels[0] = "Sun"
	sim.labels[1] = "Mercury"
	sim.labels[2] = "Venus"
	sim.labels[3] = "Earth"
	sim.labels[4] = "Moon"
	sim.labels[5] = "Mars"
	sim.labels[6] = "Jupiter"
	sim.labels[7] = "Saturn"
	sim.labels[8] = "Uranus"
	sim.labels[9] = "Neptune"

	sim.gm[0] = GM_SUN
	sim.gm[1] = GM_MERCURY
	sim.gm[2] = GM_VENUS
	sim.gm[3] = GM_EARTH
	sim.gm[4] = GM_MOON
	sim.gm[5] = GM_MARS
	sim.gm[6] = GM_JUPITER
	sim.gm[7] = GM_SATURN
	sim.gm[8] = GM_URANUS
	sim.gm[9] = GM_NEPTUNE

	simulation_set_circular_orbit(sim, 1, 0, DIST_MERCURY, 0.0)
	simulation_set_circular_orbit(sim, 2, 0, DIST_VENUS, 0.0)
	simulation_set_circular_orbit(sim, 3, 0, DIST_EARTH, 0.0)
	simulation_set_circular_orbit(sim, 4, 3, DIST_MOON, 0.0)
	simulation_set_circular_orbit(sim, 5, 0, DIST_MARS, 0.0)
	simulation_set_circular_orbit(sim, 6, 0, DIST_JUPITER, 0.0)
	simulation_set_circular_orbit(sim, 7, 0, DIST_SATURN, 0.0)
	simulation_set_circular_orbit(sim, 8, 0, DIST_URANUS, 0.0)
	simulation_set_circular_orbit(sim, 9, 0, DIST_NEPTUNE, 0.0)

	// Move the whole solar system to the barycentric frame of reference:

	total_gm :=
		GM_SUN +
		GM_MERCURY +
		GM_VENUS +
		GM_EARTH +
		GM_MOON +
		GM_MARS +
		GM_JUPITER +
		GM_SATURN +
		GM_URANUS +
		GM_NEPTUNE

	com: Vec3
	mom: Vec3

	for i in 0 ..< n {
		com.x += sim.pos_x[i] * sim.gm[i]
		com.y += sim.pos_y[i] * sim.gm[i]
		com.z += sim.pos_z[i] * sim.gm[i]

		mom.x += sim.vel_x[i] * sim.gm[i]
		mom.y += sim.vel_y[i] * sim.gm[i]
		mom.z += sim.vel_z[i] * sim.gm[i]
	}

	com /= total_gm
	mom /= total_gm

	for i in 0 ..< n {
		sim.pos_x[i] -= com.x
		sim.pos_y[i] -= com.y
		sim.pos_z[i] -= com.z

		sim.vel_x[i] -= mom.x
		sim.vel_y[i] -= mom.y
		sim.vel_z[i] -= mom.z
	}

	simulation_compute_acc(sim)
}

simulation_compute_acc :: proc(sim: ^Simulation) {
	n := len(sim.labels)

	mem.zero_slice(sim.acc_x)
	mem.zero_slice(sim.acc_y)
	mem.zero_slice(sim.acc_z)

	for i in 0 ..< n {
		pos_x := sim.pos_x[i]
		pos_y := sim.pos_y[i]
		pos_z := sim.pos_z[i]
		acc_x, acc_y, acc_z: f64

		for j in 0 ..< n {
			dx := sim.pos_x[j] - pos_x
			dy := sim.pos_y[j] - pos_y
			dz := sim.pos_z[j] - pos_z

			r2 := dx * dx + dy * dy + dz * dz + EPS2
			invr := 1.0 / math.sqrt(r2)
			s := sim.gm[j] * invr * invr * invr

			acc_x += dx * s
			acc_y += dy * s
			acc_z += dz * s
		}

		sim.acc_x[i] = acc_x
		sim.acc_y[i] = acc_y
		sim.acc_z[i] = acc_z
	}
}

simulation_step_verlet :: proc(sim: ^Simulation, dt: f64) {
	n := len(sim.labels)
	half := 0.5 * dt

	for i in 0 ..< n {
		sim.vel_x[i] += sim.acc_x[i] * half
		sim.vel_y[i] += sim.acc_y[i] * half
		sim.vel_z[i] += sim.acc_z[i] * half

		sim.pos_x[i] += sim.vel_x[i] * dt
		sim.pos_y[i] += sim.vel_y[i] * dt
		sim.pos_z[i] += sim.vel_z[i] * dt
	}

	simulation_compute_acc(sim)

	for i in 0 ..< n {
		sim.vel_x[i] += sim.acc_x[i] * half
		sim.vel_y[i] += sim.acc_y[i] * half
		sim.vel_z[i] += sim.acc_z[i] * half
	}

	sim.time += dt
	sim.iter += 1
}

Simulation_History :: struct {
	head:          int,
	time_capacity: int,
	body_capacity: int,
	positions:     [][]Vec3,
	generations:   []int,
}

simulation_history_init :: proc(
	history: ^Simulation_History,
	time_capacity: int,
	body_capacity: int,
	allocator := context.allocator,
) {
	history.time_capacity = time_capacity
	history.body_capacity = body_capacity

	history.positions = make([][]Vec3, time_capacity, allocator)
	history.generations = make([]int, time_capacity, allocator)

	for i in 0 ..< time_capacity {
		history.positions[i] = make([]Vec3, body_capacity, allocator)
	}
}

simulation_history_destroy :: proc(history: ^Simulation_History, allocator := context.allocator) {
	for i in 0 ..< history.time_capacity {
		delete(history.positions[i], allocator)
	}

	delete(history.positions, allocator)
	delete(history.generations, allocator)
}

simulation_history_record :: proc(history: ^Simulation_History, sim: ^Simulation) {
	n := len(sim.labels)
	idx := history.head

	for i in 0 ..< n {
		history.positions[idx][i] = {sim.pos_x[i], sim.pos_y[i], sim.pos_z[i]}
	}

	history.head = (history.head + 1) % history.time_capacity
	history.generations[idx] = sim.iter
}

// >------------------------------------------------------------------- Renderer

RENDER_SCALE :: 1.0 / AU
RENDER_WINDOW_WIDTH :: 1280
RENDER_WINDOW_HEIGHT :: 720
RENDER_TARGET_FPS :: 60

CAMERA_FOVY :: 45.0
CAMERA_DISTANCE :: 4.0
CAMERA_MIN_DISTANCE :: 0.01
CAMERA_MAX_DISTANCE :: 200.0
CAMERA_ORBIT_SPEED :: 0.005
CAMERA_ZOOM_FACTOR :: 0.9
CAMERA_MAX_PITCH :: 1.55

RENDER_BACKGROUND_COLOR :: rl.Color{10, 10, 10, 255}
RENDER_GRID_COLOR :: rl.Color{255, 255, 255, 12}
RENDER_GRID_SLICES :: 64
RENDER_GRID_SPACING :: 1.0
RENDER_TEXT_COLOR :: rl.Color{200, 200, 200, 255}
RENDER_TEXT_DIM_COLOR :: rl.Color{110, 110, 110, 255}
RENDER_TRAIL_ALPHA :: 0.5
RENDER_LABEL_SIZE :: 12
RENDER_HUD_SIZE :: 16
RENDER_SPHERE_RINGS :: 48
RENDER_SPHERE_SLICES :: 48

RENDER_BODY_RADII :: [N]f32{0.10, 0.015, 0.025, 0.025, 0.006, 0.018, 0.08, 0.07, 0.05, 0.05}
RENDER_BODY_COLORS :: [N]rl.Color {
	rl.YELLOW,
	rl.GRAY,
	rl.BEIGE,
	rl.SKYBLUE,
	rl.LIGHTGRAY,
	rl.RED,
	rl.ORANGE,
	rl.GOLD,
	rl.SKYBLUE,
	rl.BLUE,
}

Renderer :: struct {
	camera:   rl.Camera3D,
	yaw:      f32,
	pitch:    f32,
	distance: f32,
	follow:   int,
}

to_render_space :: proc(p: Vec3) -> rl.Vector3 {
	return {f32(p.x * RENDER_SCALE), f32(p.z * RENDER_SCALE), f32(-p.y * RENDER_SCALE)}
}

body_render_pos :: proc(sim: ^Simulation, i: int) -> rl.Vector3 {
	return to_render_space({sim.pos_x[i], sim.pos_y[i], sim.pos_z[i]})
}

renderer_update_camera :: proc(r: ^Renderer, sim: ^Simulation) {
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

	n := len(sim.labels)
	if rl.IsKeyPressed(.LEFT_BRACKET) do r.follow = (r.follow + n - 1) % n
	if rl.IsKeyPressed(.RIGHT_BRACKET) do r.follow = (r.follow + 1) % n

	offset := rl.Vector3 {
		math.cos(r.pitch) * math.sin(r.yaw),
		math.sin(r.pitch),
		math.cos(r.pitch) * math.cos(r.yaw),
	}

	r.camera.target = body_render_pos(sim, r.follow)
	r.camera.position = r.camera.target + offset * r.distance
}

// Draws a flat grid on the ecliptic plane, like rl.DrawGrid but with a custom color.
renderer_draw_grid :: proc() {
	half := f32(RENDER_GRID_SLICES / 2) * RENDER_GRID_SPACING

	for i in 0 ..= RENDER_GRID_SLICES {
		d := -half + f32(i) * RENDER_GRID_SPACING
		rl.DrawLine3D({d, 0, -half}, {d, 0, half}, RENDER_GRID_COLOR)
		rl.DrawLine3D({-half, 0, d}, {half, 0, d}, RENDER_GRID_COLOR)
	}
}

renderer_draw :: proc(r: ^Renderer, sim: ^Simulation, history: ^Simulation_History) {
	n := len(sim.labels)
	radii := RENDER_BODY_RADII
	colors := RENDER_BODY_COLORS

	rl.ClearBackground(RENDER_BACKGROUND_COLOR)
	rl.BeginMode3D(r.camera)
	renderer_draw_grid()

	for k in 1 ..< history.time_capacity {
		prev := (history.head + k - 1) % history.time_capacity
		curr := (history.head + k) % history.time_capacity

		if history.generations[prev] == 0 do continue

		for i in 0 ..< n {
			a := to_render_space(history.positions[prev][i])
			b := to_render_space(history.positions[curr][i])
			rl.DrawLine3D(a, b, rl.ColorAlpha(colors[i], RENDER_TRAIL_ALPHA))
		}
	}

	for i in 0 ..< n {
		rl.DrawSphereEx(
			body_render_pos(sim, i),
			radii[i],
			RENDER_SPHERE_RINGS,
			RENDER_SPHERE_SLICES,
			colors[i],
		)
	}

	rl.EndMode3D()

	forward := r.camera.target - r.camera.position

	for i in 0 ..< n {
		p := body_render_pos(sim, i)
		if rl.Vector3DotProduct(forward, p - r.camera.position) <= 0 do continue

		s := rl.GetWorldToScreen(p, r.camera)
		label := strings.clone_to_cstring(sim.labels[i], context.temp_allocator)
		rl.DrawText(label, i32(s.x) + 6, i32(s.y) - 6, RENDER_LABEL_SIZE, RENDER_TEXT_DIM_COLOR)
	}
}

renderer_draw_hud :: proc(r: ^Renderer, sim: ^Simulation, steps_per_frame: int, paused: bool) {
	status := fmt.ctprintf(
		"%d fps   t = %.2f years   steps/frame = %d   following: %s%s",
		rl.GetFPS(),
		sim.time / YEAR,
		steps_per_frame,
		sim.labels[r.follow],
		paused ? "   [PAUSED]" : "",
	)

	rl.DrawText(status, 10, 10, RENDER_HUD_SIZE, RENDER_TEXT_COLOR)
	rl.DrawText(
		"drag: orbit   wheel: zoom   [ ]: switch body   space: pause   +/-: speed",
		10,
		rl.GetScreenHeight() - 24,
		RENDER_HUD_SIZE,
		RENDER_TEXT_DIM_COLOR,
	)
}

// >----------------------------------------------------------------------- Main

DT :: 6.0 * 3600.0
STEPS_PER_FRAME :: 4
MAX_STEPS_PER_FRAME :: 4096
RECORD_EVERY :: 4
HISTORY_CAPACITY :: 2048

main :: proc() {
	sim: Simulation
	simulation_init(&sim, N)
	defer simulation_destroy(&sim)

	simulation_init_solar_system(&sim)

	history: Simulation_History
	simulation_history_init(&history, HISTORY_CAPACITY, N)
	defer simulation_history_destroy(&history)

	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(RENDER_WINDOW_WIDTH, RENDER_WINDOW_HEIGHT, "Nobody")
	defer rl.CloseWindow()

	rl.SetTargetFPS(RENDER_TARGET_FPS)

	renderer := Renderer {
		camera = {up = {0, 1, 0}, fovy = CAMERA_FOVY, projection = .PERSPECTIVE},
		yaw = 0.8,
		pitch = 0.6,
		distance = CAMERA_DISTANCE,
	}

	steps_per_frame := STEPS_PER_FRAME
	paused := false

	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.SPACE) do paused = !paused
		if rl.IsKeyPressed(.EQUAL) do steps_per_frame = min(steps_per_frame * 2, MAX_STEPS_PER_FRAME)
		if rl.IsKeyPressed(.MINUS) do steps_per_frame = max(steps_per_frame / 2, 1)

		if !paused {
			for _ in 0 ..< steps_per_frame {
				simulation_step_verlet(&sim, DT)
				if sim.iter % RECORD_EVERY == 0 {
					simulation_history_record(&history, &sim)
				}
			}
		}

		renderer_update_camera(&renderer, &sim)

		rl.BeginDrawing()
		renderer_draw(&renderer, &sim, &history)
		renderer_draw_hud(&renderer, &sim, steps_per_frame, paused)
		rl.EndDrawing()

		free_all(context.temp_allocator)
	}
}
