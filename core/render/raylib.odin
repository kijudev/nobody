package render

import "core:math"
import "core:strings"
import rl "vendor:raylib"

SPHERE_RINGS :: 48
SPHERE_SLICES :: 48

foreign import raylib "system:raylib"
@(default_calling_convention = "c")
foreign raylib {
	rlSetClipPlanes :: proc(near, far: f64) ---
}

// Codepoints baked into loaded fonts: printable ASCII plus a few symbols.
FONT_EXTRA_CODEPOINTS :: [?]rune{'·', '°', '×', '←', '↑', '→', '↓'}

Backend_Font :: struct {
	font:    rl.Font,
	spacing: f32,
}

Backend :: struct {
	sphere: rl.Model,
	fonts:  [dynamic]Backend_Font,
}

backend_init :: proc(b: ^Backend, title: cstring, width, height: i32, target_fps: i32) {
	rl.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT, .VSYNC_HINT})
	rl.InitWindow(width, height, title)
	rl.SetTargetFPS(target_fps)

	b.sphere = rl.LoadModelFromMesh(rl.GenMeshSphere(1, SPHERE_RINGS, SPHERE_SLICES))

	// The built-in font is a bitmap drawn at its 10 px base size with 1 px spacing.
	b.fonts = make([dynamic]Backend_Font)
	append(&b.fonts, Backend_Font{rl.GetFontDefault(), 1})
}

backend_destroy :: proc(b: ^Backend) {
	for f in b.fonts[1:] do rl.UnloadFont(f.font)
	delete(b.fonts)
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

renderer_load_font :: proc(r: ^Renderer, path: string, size: int) -> (Font, bool) {
	codepoints: [dynamic]rune
	codepoints.allocator = context.temp_allocator
	for c in rune(32) ..= 126 do append(&codepoints, c)
	extra := FONT_EXTRA_CODEPOINTS
	append(&codepoints, ..extra[:])

	cpath := strings.clone_to_cstring(path, context.temp_allocator)
	font := rl.LoadFontEx(cpath, i32(size), raw_data(codepoints), i32(len(codepoints)))

	if font.texture.id == rl.GetFontDefault().texture.id do return DEFAULT_FONT, false
	rl.SetTextureFilter(font.texture, .POINT)

	append(&r.backend.fonts, Backend_Font{font, 0})
	return Font(len(r.backend.fonts) - 1), true
}

renderer_font_size :: proc(r: ^Renderer, font: Font) -> f32 {
	return f32(r.backend.fonts[font].font.baseSize)
}

renderer_measure_text :: proc(r: ^Renderer, font: Font, text: string) -> Vec2 {
	f := r.backend.fonts[font]
	ctext := strings.clone_to_cstring(text, context.temp_allocator)
	return rl.MeasureTextEx(f.font, ctext, f32(f.font.baseSize), f.spacing)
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
		rl.DrawRectangleV(pixel_snap(r.pos), pixel_snap(r.size), rl.Color(r.color))
	}

	for t in f.texts {
		font := b.fonts[t.font]
		text := strings.clone_to_cstring(t.text, context.temp_allocator)
		size := f32(font.font.baseSize)
		rl.DrawTextEx(font.font, text, pixel_snap(t.pos), size, font.spacing, rl.Color(t.color))
	}

	rl.EndDrawing()
}

pixel_snap :: proc(p: Vec2) -> Vec2 {
	return {math.round(p.x), math.round(p.y)}
}
