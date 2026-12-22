package sim

import "base:intrinsics"
import "core:math"
import "core:simd"
import "core:strings"

AU :: 149597870.7
DAY :: 86400.0
YEAR :: 365.25 * DAY
EPS2 :: 1e-10

Vec3 :: [3]f64
Color :: [3]u8

// For bodies without a known color.
DEFAULT_BODY_COLOR :: Color{130, 130, 130}

// Number of f64 lanes processed at once by the vectorized loops.
LANES :: 4
F64x :: #simd[LANES]f64
F64x4 :: #simd[4]f64

Body_Kind :: enum u8 {
	Star,
	Planet,
	Dwarf_Planet,
	Moon,
	Small_Body,
}

// Static description of a body. Not touched by the integrator.
Body_Info :: struct {
	label:  string,
	kind:   Body_Kind,
	radius: f64,
	color:  Color,
}

// Full description of a single body, used to add it to the simulation.
Body :: struct {
	using info: Body_Info,
	gm:         f64,
	pos:        Vec3,
	vel:        Vec3,
}

Simulation :: struct {
	// Number of bodies added, at most the capacity given to init.
	count:   int,

	// Simulation:
	pos_x:   []f64,
	pos_y:   []f64,
	pos_z:   []f64,
	vel_x:   []f64,
	vel_y:   []f64,
	vel_z:   []f64,
	acc_x:   []f64,
	acc_y:   []f64,
	acc_z:   []f64,
	gm:      []f64,

	// Bodies from `massive` onwards have no GM and do not attract others.
	massive: int,
	info:    []Body_Info,

	// Time:
	epoch:   f64, // Julian Date (TDB) at which time = 0, see julian_date.
	time:    f64, // Seconds since the epoch.
	iter:    int, // Number of steps taken.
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

	sim.info = make([]Body_Info, capacity, allocator)
}

destroy :: proc(sim: ^Simulation, allocator := context.allocator) {
	for info in sim.info[:sim.count] do delete(info.label, allocator)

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

	delete(sim.info, allocator)
}

// Adds a body and returns its index. Massive bodies must be added before
// massless ones, so that only the first `massive` bodies attract others.
add_body :: proc(sim: ^Simulation, body: Body, allocator := context.allocator) -> int {
	assert(sim.count < len(sim.gm), "simulation is full")
	assert(body.gm == 0 || sim.massive == sim.count, "massive bodies must be added first")

	i := sim.count
	sim.count += 1
	if body.gm > 0 do sim.massive += 1

	sim.pos_x[i], sim.pos_y[i], sim.pos_z[i] = body.pos.x, body.pos.y, body.pos.z
	sim.vel_x[i], sim.vel_y[i], sim.vel_z[i] = body.vel.x, body.vel.y, body.vel.z
	sim.gm[i] = body.gm
	sim.info[i] = body.info
	sim.info[i].label = strings.clone(body.label, allocator)

	return i
}

body_pos :: proc(sim: ^Simulation, i: int) -> Vec3 {
	return {sim.pos_x[i], sim.pos_y[i], sim.pos_z[i]}
}

body_vel :: proc(sim: ^Simulation, i: int) -> Vec3 {
	return {sim.vel_x[i], sim.vel_y[i], sim.vel_z[i]}
}

set_circular_orbit :: proc(sim: ^Simulation, body, center: int, r: f64, angle: f64) {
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

move_to_barycenter :: proc(sim: ^Simulation) {
	n := sim.count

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

// Computes accelerations of LANES bodies at once, one body per lane, with the
// remainder handled by compute_acc_scalar. Self-interaction needs no masking:
// EPS2 keeps r2 non-zero and dx, dy, dz are zero, so it contributes nothing.
compute_acc :: proc(sim: ^Simulation) {
	n := sim.count
	i := 0

	for ; i + LANES <= n; i += LANES {
		pos_x := intrinsics.unaligned_load(cast(^F64x)&sim.pos_x[i])
		pos_y := intrinsics.unaligned_load(cast(^F64x)&sim.pos_y[i])
		pos_z := intrinsics.unaligned_load(cast(^F64x)&sim.pos_z[i])
		acc_x, acc_y, acc_z: F64x

		for j in 0 ..< sim.massive {
			dx := F64x(sim.pos_x[j]) - pos_x
			dy := F64x(sim.pos_y[j]) - pos_y
			dz := F64x(sim.pos_z[j]) - pos_z

			r2 := dx * dx + dy * dy + dz * dz + EPS2
			invr := 1.0 / simd.sqrt(r2)
			s := F64x(sim.gm[j]) * invr * invr * invr

			acc_x += dx * s
			acc_y += dy * s
			acc_z += dz * s
		}

		intrinsics.unaligned_store(cast(^F64x)&sim.acc_x[i], acc_x)
		intrinsics.unaligned_store(cast(^F64x)&sim.acc_y[i], acc_y)
		intrinsics.unaligned_store(cast(^F64x)&sim.acc_z[i], acc_z)
	}

	for ; i < n; i += 1 do compute_acc_scalar(sim, i)
}

@(private = "file")
compute_acc_scalar :: proc(sim: ^Simulation, i: int) {
	pos_x := sim.pos_x[i]
	pos_y := sim.pos_y[i]
	pos_z := sim.pos_z[i]
	acc_x, acc_y, acc_z: f64

	for j in 0 ..< sim.massive {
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

step_verlet :: proc(sim: ^Simulation, dt: f64) {
	n := sim.count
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
