package engine

import "core:fmt"
import "core:math"
import "core:mem"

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


// >----------------------------------------------------------------------- Main

main :: proc() {
	fmt.println("Engine")
}
