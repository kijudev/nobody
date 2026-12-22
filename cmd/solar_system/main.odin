package main

import rl "vendor:raylib"

import "../../core/render"
import "../../core/sim"

// >------------------------------------------------------------------ Constants

// A body on a circular orbit around an earlier body in the table, or at the
// origin when center is -1. GM in km^3/s^2, radius in km, distance in AU.
Planet :: struct {
	label:    string,
	kind:     sim.Body_Kind,
	gm:       f64,
	radius:   f64,
	center:   int,
	distance: f64,
}

SOLAR_SYSTEM := [?]Planet {
	{"Sun", .Star, 132712440041.279419, 695700, -1, 0},
	{"Mercury", .Planet, 22031.868551, 2439.4, 0, 0.387098},
	{"Venus", .Planet, 324858.592, 6051.8, 0, 0.723332},
	{"Earth", .Planet, 398600.435507, 6371.0, 0, 1.0},
	{"Moon", .Moon, 4902.800118, 1737.4, 3, 0.00257},
	{"Mars", .Planet, 42828.375816, 3389.5, 0, 1.523679},
	{"Jupiter", .Planet, 126712764.1, 69911, 0, 5.20260},
	{"Saturn", .Planet, 37940584.8418, 58232, 0, 9.5549},
	{"Uranus", .Planet, 5794556.4, 25362, 0, 19.2184},
	{"Neptune", .Planet, 6836527.10058, 24622, 0, 30.07},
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
	sim.init(s, len(SOLAR_SYSTEM))

	// Nominal only: the circular orbits do not match the real Solar System at any date.
	s.epoch = sim.J2000

	for planet in SOLAR_SYSTEM {
		body := sim.Body {
			label  = planet.label,
			kind   = planet.kind,
			gm     = planet.gm,
			radius = planet.radius,
		}

		i := sim.add_body(s, body)
		if planet.center >= 0 {
			sim.set_circular_orbit(s, i, planet.center, planet.distance * sim.AU, 0)
		}
	}

	sim.move_to_barycenter(s)
	sim.compute_acc(s)
}

// >----------------------------------------------------------------------- Main

main :: proc() {
	s: sim.Simulation
	init_solar_system(&s)
	defer sim.destroy(&s)

	history: sim.History
	sim.history_init(&history, HISTORY_CAPACITY, s.count)
	defer sim.history_destroy(&history)

	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "Nobody")
	defer rl.CloseWindow()

	rl.SetTargetFPS(TARGET_FPS)

	renderer: render.Renderer
	render.init(&renderer)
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
