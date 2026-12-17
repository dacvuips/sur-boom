class_name FpsCap
## Giới hạn khung hình (FPS): luôn cố định 60, khớp với nhịp physics 60 tick/giây.
## Không còn cho người chơi chọn mức khác; giá trị cũ lưu trong cài đặt (120/144/…) bị bỏ qua.
## VSync luôn bật (project.godot).

const FPS := 60

## gọi một lần khi game khởi động
static func init() -> void:
	Engine.max_fps = FPS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
