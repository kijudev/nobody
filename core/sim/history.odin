package sim

// Ring buffer of past body positions, stored as one row of `bodies` positions
// per record.
History :: struct {
	positions: []Vec3,
	bodies:    int,
	capacity:  int,
	head:      int,
	count:     int,
}

history_init :: proc(
	history: ^History,
	capacity: int,
	bodies: int,
	allocator := context.allocator,
) {
	history^ = History {
		positions = make([]Vec3, capacity * bodies, allocator),
		bodies    = bodies,
		capacity  = capacity,
	}
}

history_destroy :: proc(history: ^History, allocator := context.allocator) {
	delete(history.positions, allocator)
}

history_record :: proc(history: ^History, sim: ^Simulation) {
	row := history.positions[history.head * history.bodies:][:sim.count]

	for &pos, i in row {
		pos = {sim.pos_x[i], sim.pos_y[i], sim.pos_z[i]}
	}

	history.head = (history.head + 1) % history.capacity
	history.count = min(history.count + 1, history.capacity)
}

// Returns the k-th oldest record, for k in [0, count).
history_row :: proc(history: ^History, k: int) -> []Vec3 {
	oldest := (history.head - history.count + history.capacity) % history.capacity
	idx := (oldest + k) % history.capacity
	return history.positions[idx * history.bodies:][:history.bodies]
}
