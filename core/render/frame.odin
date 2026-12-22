package render

import "core:math/linalg"
import "core:strings"

Vec2 :: [2]f32
Vec3 :: [3]f32
Color :: [4]u8

Camera :: struct {
	position: Vec3,
	target:   Vec3,
	up:       Vec3,
	fovy:     f32,
	near:     f32,
	far:      f32,
}

Sphere :: struct {
	center: Vec3,
	radius: f32,
	color:  Color,
}

Line_Vertex :: struct {
	pos:   Vec3,
	color: Color,
}

Rect :: struct {
	pos:   Vec2,
	size:  Vec2,
	color: Color,
}

Font :: distinct u32
DEFAULT_FONT :: Font(0)

Text :: struct {
	pos:   Vec2,
	font:  Font,
	color: Color,
	text:  string,
}

Frame :: struct {
	clear_color: Color,
	camera:      Camera,
	spheres:     [dynamic]Sphere,
	lines:       [dynamic]Line_Vertex,
	rects:       [dynamic]Rect,
	texts:       [dynamic]Text,
}

frame_init :: proc(f: ^Frame, allocator := context.allocator) {
	f^ = Frame {
		spheres = make([dynamic]Sphere, allocator),
		lines   = make([dynamic]Line_Vertex, allocator),
		rects   = make([dynamic]Rect, allocator),
		texts   = make([dynamic]Text, allocator),
	}
}

frame_destroy :: proc(f: ^Frame) {
	delete(f.spheres)
	delete(f.lines)
	delete(f.rects)
	delete(f.texts)
}

frame_clear :: proc(f: ^Frame) {
	clear(&f.spheres)
	clear(&f.lines)
	clear(&f.rects)
	clear(&f.texts)
}

frame_add_sphere :: proc(f: ^Frame, center: Vec3, radius: f32, color: Color) {
	append(&f.spheres, Sphere{center, radius, color})
}

frame_add_line :: proc(f: ^Frame, a, b: Vec3, color: Color) {
	append(&f.lines, Line_Vertex{a, color}, Line_Vertex{b, color})
}

// Screen-space rectangle, drawn after the 3D scene and before text.
frame_add_rect :: proc(f: ^Frame, pos, size: Vec2, color: Color) {
	append(&f.rects, Rect{pos, size, color})
}

frame_add_text :: proc(f: ^Frame, pos: Vec2, font: Font, color: Color, text: string) {
	append(&f.texts, Text{pos, font, color, strings.clone(text, context.temp_allocator)})
}

camera_view_projection :: proc(c: Camera, aspect: f32) -> matrix[4, 4]f32 {
	proj := linalg.matrix4_perspective_f32(c.fovy * linalg.RAD_PER_DEG, aspect, c.near, c.far)
	view := linalg.matrix4_look_at_f32(c.position, c.target, c.up)
	return proj * view
}

project :: proc(vp: matrix[4, 4]f32, screen: Vec2, p: Vec3) -> (pos: Vec2, ok: bool) {
	clip := vp * [4]f32{p.x, p.y, p.z, 1}
	if clip.w <= 0 do return {}, false

	ndc := clip.xy / clip.w
	return {(ndc.x + 1) * 0.5 * screen.x, (1 - ndc.y) * 0.5 * screen.y}, true
}

// >---------------------------------------------------------------------- Input

Key :: enum u8 {
	Space,
	Equal,
	Minus,
	Left,
	Right,
	Up,
	Down,
	Left_Bracket,
	Right_Bracket,
}

Mouse_Button :: enum u8 {
	Left,
	Right,
}

Input :: struct {
	screen:      Vec2,
	fps:         int,
	pressed:     bit_set[Key],
	mouse_down:  bit_set[Mouse_Button],
	mouse_delta: Vec2,
	wheel:       f32,
}
