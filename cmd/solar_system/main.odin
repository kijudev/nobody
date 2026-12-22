package main

import "core:fmt"
import rl "vendor:raylib"

import "../../core/render"
import "../../core/sim"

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

// Short enough for the fastest inner moons (Amalthea orbits in ~12 h).
DT :: 600.0
STEPS_PER_FRAME :: 64
MAX_STEPS_PER_FRAME :: 128
RECORD_EVERY :: 8
HISTORY_CAPACITY :: 2048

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

	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "Nobody")
	defer rl.CloseWindow()

	rl.SetTargetFPS(TARGET_FPS)

	renderer: render.Renderer
	render.init(&renderer, tilt = render.ECLIPTIC_OBLIQUITY)
	defer render.destroy(&renderer)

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
