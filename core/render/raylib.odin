package render

import "core:strings"
import rl "vendor:raylib"

SPHERE_RINGS :: 48
SPHERE_SLICES :: 48

foreign import raylib "system:raylib"
@(default_calling_convention = "c")
foreign raylib {
	rlSetClipPlanes :: proc(near, far: f64) ---
}

Backend :: struct {
	sphere: rl.Model,
}

backend_init :: proc(b: ^Backend, title: cstring, width, height: i32, target_fps: i32) {
	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(width, height, title)
	rl.SetTargetFPS(target_fps)

	b.sphere = rl.LoadModelFromMesh(rl.GenMeshSphere(1, SPHERE_RINGS, SPHERE_SLICES))
}

backend_destroy :: proc(b: ^Backend) {
	rl.UnloadModel(b.sphere)
	rl.CloseWindow()
}

should_close :: proc(r: ^Renderer) -> bool {
	return rl.WindowShouldClose()
}

RAYLIB_KEYS := [Key]rl.KeyboardKey {
	.Space         = .SPACE,
	.Equal         = .EQUAL,
	.Minus         = .MINUS,
	.Left          = .LEFT,
	.Right         = .RIGHT,
	.Up            = .UP,
	.Down          = .DOWN,
	.Left_Bracket  = .LEFT_BRACKET,
	.Right_Bracket = .RIGHT_BRACKET,
}

RAYLIB_MOUSE_BUTTONS := [Mouse_Button]rl.MouseButton {
	.Left  = .LEFT,
	.Right = .RIGHT,
}

renderer_poll_input :: proc(r: ^Renderer) -> (input: Input) {
	input.screen = {f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())}
	input.fps = int(rl.GetFPS())
	input.mouse_delta = rl.GetMouseDelta()
	input.wheel = rl.GetMouseWheelMove()

	for rk, key in RAYLIB_KEYS {
		if rl.IsKeyPressed(rk) do input.pressed += {key}
	}

	for rb, button in RAYLIB_MOUSE_BUTTONS {
		if rl.IsMouseButtonDown(rb) do input.mouse_down += {button}
	}

	return
}

backend_draw :: proc(b: ^Backend, f: ^Frame) {
	c := f.camera

	rl.BeginDrawing()
	rl.ClearBackground(rl.Color(f.clear_color))

	rlSetClipPlanes(f64(c.near), f64(c.far))
	rl.BeginMode3D(
		{
			position = c.position,
			target = c.target,
			up = c.up,
			fovy = c.fovy,
			projection = .PERSPECTIVE,
		},
	)

	for i := 0; i + 1 < len(f.lines); i += 2 {
		a, z := f.lines[i], f.lines[i + 1]
		rl.DrawLine3D(a.pos, z.pos, rl.Color(a.color))
	}

	for s in f.spheres {
		rl.DrawModel(b.sphere, s.center, s.radius, rl.Color(s.color))
	}

	rl.EndMode3D()

	for r in f.rects {
		rl.DrawRectangleV(r.pos, r.size, rl.Color(r.color))
	}

	for t in f.texts {
		text := strings.clone_to_cstring(t.text, context.temp_allocator)
		rl.DrawText(text, i32(t.pos.x), i32(t.pos.y), i32(t.size), rl.Color(t.color))
	}

	rl.EndDrawing()
}
