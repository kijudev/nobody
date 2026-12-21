package sim

History :: struct {
	head:          int,
	time_capacity: int,
	body_capacity: int,
	positions:     [][]Vec3,
	generations:   []int,
}

history_init :: proc(
	history: ^History,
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

history_destroy :: proc(history: ^History, allocator := context.allocator) {
	for i in 0 ..< history.time_capacity {
		delete(history.positions[i], allocator)
	}

	delete(history.positions, allocator)
	delete(history.generations, allocator)
}

history_record :: proc(history: ^History, sim: ^Simulation) {
	n := len(sim.labels)
	idx := history.head

	for i in 0 ..< n {
		history.positions[idx][i] = {sim.pos_x[i], sim.pos_y[i], sim.pos_z[i]}
	}

	history.head = (history.head + 1) % history.time_capacity
	history.generations[idx] = sim.iter
}
