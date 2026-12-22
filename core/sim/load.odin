package sim

import "core:encoding/json"
import "core:os"
import "core:slice"

Load_Error :: union {
	os.Error,
	json.Unmarshal_Error,
}

@(private = "file")
Body_File :: struct {
	epoch_jd_tdb: f64,
	bodies:       []Body_Entry,
}

@(private = "file")
Body_Entry :: struct {
	name:        string,
	kind:        string,
	gm:          f64,
	gm_estimate: f64,
	radius:      f64,
	pos:         Vec3,
	vel:         Vec3,
}

@(private = "file")
KIND_NAMES := [Body_Kind]string {
	.Star         = "star",
	.Planet       = "planet",
	.Dwarf_Planet = "dwarf_planet",
	.Moon         = "moon",
	.Small_Body   = "small_body",
}

load :: proc(
	sim: ^Simulation,
	path: string,
	limit := -1,
	use_estimates := false,
	allocator := context.allocator,
) -> Load_Error {
	data := os.read_entire_file(path, context.temp_allocator) or_return

	file: Body_File
	json.unmarshal(data, &file, allocator = context.temp_allocator) or_return

	entries := file.bodies
	if limit >= 0 do entries = entries[:min(limit, len(entries))]

	if use_estimates {
		for &entry in entries {
			if entry.gm == 0 do entry.gm = entry.gm_estimate
		}
	}

	slice.stable_sort_by(entries, proc(a, b: Body_Entry) -> bool {
		return a.gm > 0 && b.gm == 0
	})

	init(sim, len(entries), allocator)
	sim.epoch = file.epoch_jd_tdb

	for entry in entries {
		body := Body {
			label  = entry.name,
			kind   = parse_kind(entry.kind),
			gm     = entry.gm,
			radius = entry.radius,
			pos    = entry.pos,
			vel    = entry.vel,
		}
		add_body(sim, body, allocator)
	}

	compute_acc(sim)
	return nil
}

@(private = "file")
parse_kind :: proc(name: string) -> Body_Kind {
	for kind_name, kind in KIND_NAMES do if kind_name == name do return kind
	return .Small_Body
}
