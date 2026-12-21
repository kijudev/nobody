package sim

import "core:math"
import "core:mem"

AU :: 149597870.7
DAY :: 86400.0
YEAR :: 365.25 * DAY
EPS2 :: 1e-10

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

init :: proc(sim: ^Simulation, capacity: int, allocator := context.allocator) {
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

destroy :: proc(sim: ^Simulation, allocator := context.allocator) {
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

set_circular_orbit :: proc(sim: ^Simulation, body: int, center: int, r: f64, angle: f64) {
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

// Moves all bodies to the barycentric frame of reference.
move_to_barycenter :: proc(sim: ^Simulation) {
	n := len(sim.labels)

	total_gm: f64
	com: Vec3
	mom: Vec3

	for i in 0 ..< n {
		total_gm += sim.gm[i]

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
}

compute_acc :: proc(sim: ^Simulation) {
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

step_verlet :: proc(sim: ^Simulation, dt: f64) {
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

	compute_acc(sim)

	for i in 0 ..< n {
		sim.vel_x[i] += sim.acc_x[i] * half
		sim.vel_y[i] += sim.acc_y[i] * half
		sim.vel_z[i] += sim.acc_z[i] * half
	}

	sim.time += dt
	sim.iter += 1
}
