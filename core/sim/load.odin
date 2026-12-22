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
	bodies:       []Body_Record,
}

@(private = "file")
Body_Record :: struct {
	name:        string,
	kind:        string,
	gm:          f64,
	gm_estimate: f64,
	radius:      f64,
	pos:         Vec3,
	vel:         Vec3,
	color:       Maybe(Color),
}

@(private = "file")
BODY_KIND_NAMES := [Body_Kind]string {
	.Star         = "star",
	.Planet       = "planet",
	.Dwarf_Planet = "dwarf_planet",
	.Moon         = "moon",
	.Small_Body   = "small_body",
}

simulation_load_from_file :: proc(
	sim: ^Simulation,
	path: string,
	limit := -1,
	use_estimates := false,
	allocator := context.allocator,
) -> Load_Error {
	data := os.read_entire_file(path, context.temp_allocator) or_return

	file: Body_File
	json.unmarshal(data, &file, allocator = context.temp_allocator) or_return

	bodies := file.bodies
	if limit >= 0 do bodies = bodies[:min(limit, len(bodies))]

	if use_estimates {
		for &entry in bodies {
			if entry.gm == 0 do entry.gm = entry.gm_estimate
		}
	}

	slice.stable_sort_by(bodies, proc(a, b: Body_Record) -> bool {
		return a.gm > 0 && b.gm == 0
	})

	init(sim, len(bodies), allocator)
	sim.epoch = file.epoch_jd_tdb

	for entry in bodies {
		body := Body {
			info = {
				label = entry.name,
				kind = parse_kind(entry.kind),
				radius = entry.radius,
				color = entry.color.? or_else DEFAULT_BODY_COLOR,
			},
			gm = entry.gm,
			pos = entry.pos,
			vel = entry.vel,
		}
		add_body(sim, body, allocator)
	}

	compute_acc(sim)
	return nil
}

@(private = "file")
parse_kind :: proc(name: string) -> Body_Kind {
	for kind_name, kind in BODY_KIND_NAMES do if kind_name == name do return kind
	return .Small_Body
}
