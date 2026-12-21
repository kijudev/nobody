package engine

import "core:fmt"
import "core:math"
import "core:mem"

// >------------------------------------------------------------------ Constants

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

AU :: 149597870.7
DAY :: 86400.0
YEAR :: 365.25 * DAY

EPS2 :: 1e-10

// >----------------------------------------------------------------- Simulation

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
}

main :: proc() {
	fmt.println("Engine")
}
