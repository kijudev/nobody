package render

Renderer :: struct {
	backend: Backend,
	frame:   Frame,
}

renderer_init :: proc(r: ^Renderer, title: cstring, width, height, target_fps: i32) {
	backend_init(&r.backend, title, width, height, target_fps)
	frame_init(&r.frame)
}

renderer_destroy :: proc(r: ^Renderer) {
	frame_destroy(&r.frame)
	backend_destroy(&r.backend)
}

renderer_begin_frame :: proc(r: ^Renderer) -> ^Frame {
	frame_clear(&r.frame)
	return &r.frame
}

renderer_present :: proc(r: ^Renderer) {
	backend_draw(&r.backend, &r.frame)
}
