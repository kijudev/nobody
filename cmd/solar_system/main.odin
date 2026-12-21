package main

import rl "vendor:raylib"

import "../../core/render"
import "../../core/sim"

// >------------------------------------------------------------------ Constants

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

DIST_MERCURY :: 0.387098 * sim.AU
DIST_VENUS :: 0.723332 * sim.AU
DIST_EARTH :: 1.0 * sim.AU
DIST_MOON :: 0.00257 * sim.AU
DIST_MARS :: 1.523679 * sim.AU
DIST_JUPITER :: 5.20260 * sim.AU
DIST_SATURN :: 9.5549 * sim.AU
DIST_URANUS :: 19.2184 * sim.AU
DIST_NEPTUNE :: 30.07 * sim.AU

// Exaggerated radii in AU, indexed like the bodies in init_solar_system.
BODY_RADII := [N]f32{0.10, 0.015, 0.025, 0.025, 0.006, 0.018, 0.08, 0.07, 0.05, 0.05}
BODY_COLORS := [N]rl.Color {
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

WINDOW_WIDTH :: 1280
WINDOW_HEIGHT :: 720
TARGET_FPS :: 60

DT :: 6.0 * 3600.0
STEPS_PER_FRAME :: 4
MAX_STEPS_PER_FRAME :: 4096
RECORD_EVERY :: 4
HISTORY_CAPACITY :: 2048

// >--------------------------------------------------------------- Solar System

init_solar_system :: proc(s: ^sim.Simulation) {
	s.labels[0] = "Sun"
	s.labels[1] = "Mercury"
	s.labels[2] = "Venus"
	s.labels[3] = "Earth"
	s.labels[4] = "Moon"
	s.labels[5] = "Mars"
	s.labels[6] = "Jupiter"
	s.labels[7] = "Saturn"
	s.labels[8] = "Uranus"
	s.labels[9] = "Neptune"

	s.gm[0] = GM_SUN
	s.gm[1] = GM_MERCURY
	s.gm[2] = GM_VENUS
	s.gm[3] = GM_EARTH
	s.gm[4] = GM_MOON
	s.gm[5] = GM_MARS
	s.gm[6] = GM_JUPITER
	s.gm[7] = GM_SATURN
	s.gm[8] = GM_URANUS
	s.gm[9] = GM_NEPTUNE

	sim.set_circular_orbit(s, 1, 0, DIST_MERCURY, 0.0)
	sim.set_circular_orbit(s, 2, 0, DIST_VENUS, 0.0)
	sim.set_circular_orbit(s, 3, 0, DIST_EARTH, 0.0)
	sim.set_circular_orbit(s, 4, 3, DIST_MOON, 0.0)
	sim.set_circular_orbit(s, 5, 0, DIST_MARS, 0.0)
	sim.set_circular_orbit(s, 6, 0, DIST_JUPITER, 0.0)
	sim.set_circular_orbit(s, 7, 0, DIST_SATURN, 0.0)
	sim.set_circular_orbit(s, 8, 0, DIST_URANUS, 0.0)
	sim.set_circular_orbit(s, 9, 0, DIST_NEPTUNE, 0.0)

	sim.move_to_barycenter(s)
	sim.compute_acc(s)
}

// >----------------------------------------------------------------------- Main

main :: proc() {
	s: sim.Simulation
	sim.init(&s, N)
	defer sim.destroy(&s)

	init_solar_system(&s)

	history: sim.History
	sim.history_init(&history, HISTORY_CAPACITY, N)
	defer sim.history_destroy(&history)

	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "Nobody")
	defer rl.CloseWindow()

	rl.SetTargetFPS(TARGET_FPS)

	renderer: render.Renderer
	render.init(&renderer, BODY_RADII[:], BODY_COLORS[:])

	steps_per_frame := STEPS_PER_FRAME
	paused := false

	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.SPACE) do paused = !paused
		if rl.IsKeyPressed(.EQUAL) do steps_per_frame = min(steps_per_frame * 2, MAX_STEPS_PER_FRAME)
		if rl.IsKeyPressed(.MINUS) do steps_per_frame = max(steps_per_frame / 2, 1)

		if !paused {
			for _ in 0 ..< steps_per_frame {
				sim.step_verlet(&s, DT)
				if s.iter % RECORD_EVERY == 0 {
					sim.history_record(&history, &s)
				}
			}
		}

		render.update_camera(&renderer, &s)

		rl.BeginDrawing()
		render.draw(&renderer, &s, &history)
		render.draw_hud(&renderer, &s, steps_per_frame, paused)
		rl.EndDrawing()

		free_all(context.temp_allocator)
	}
}
