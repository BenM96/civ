class_name RoundTurnButton
extends Button
## The big round End Turn button in the bottom right corner (Hud), apart
## from the bars. Its icon says what clicking it (or pressing Space - the
## very same thing, see Game._on_end_turn_pressed()) does:
##   END      - a play triangle: end the turn;
##   NEXT     - a bouncing arch-shaped arrow: something wants your attention
##              (see Attention) - opens it;
##   SKIPPING - a pause sign: idle turns are being skipped - stop on this one;
##   WAITING  - a ticking clock: a network game is waiting for the other
##              human players to end their turn - take the turn back.
## A short caption beside the circle names it too.

enum Mode { END, NEXT, SKIPPING, WAITING }

const DIAMETER := 84.0
## Room for the caption to the left of the circle.
const CAPTION_WIDTH := 96.0
const FILL := Color(0.22, 0.16, 0.13)
const FILL_HOVER := Color(0.3, 0.22, 0.17)
const RIM := Color(1.0, 0.75, 0.3)
const NEXT_RIM := Color(1.0, 0.85, 0.35)
const SKIP_RIM := Color(0.45, 0.85, 1.0)
const ICON := Color(1.0, 0.93, 0.8)

var mode := Mode.END
## Shown in the caption while WAITING, e.g. "Waiting (2)".
var waiting_count := 0
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(DIAMETER + CAPTION_WIDTH, DIAMETER)
	focus_mode = Control.FOCUS_NONE  # Space is the game's, not the button's.
	flat = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func set_mode(new_mode: Mode, count := 0) -> void:
	if new_mode == mode and count == waiting_count:
		return
	mode = new_mode
	waiting_count = count
	queue_redraw()


func _process(delta: float) -> void:
	if (mode == Mode.NEXT or mode == Mode.WAITING) and not disabled:
		_time += delta
		queue_redraw()  # The arrow bounces; the clock's hand turns.


## Round: only clicks inside the circle (or on the caption) count.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(_centre()) <= DIAMETER / 2 \
		or Rect2(0, DIAMETER / 2 - 14, CAPTION_WIDTH, 28).has_point(point)


## The circle's centre: at the right-hand end, the caption to its left.
func _centre() -> Vector2:
	return Vector2(size.x - DIAMETER / 2, DIAMETER / 2)


func _draw() -> void:
	var centre := _centre()
	var r := DIAMETER / 2 - 3
	var rim := RIM
	match mode:
		Mode.NEXT:
			rim = NEXT_RIM
		Mode.SKIPPING:
			rim = SKIP_RIM
	var hover := is_hovered() and not disabled
	draw_circle(centre + Vector2(0, 3), r, Color(0, 0, 0, 0.35))  # Shadow.
	draw_circle(centre, r, FILL_HOVER if hover else FILL)
	draw_arc(centre, r, 0, TAU, 64, rim, 4.0 if hover else 3.0, true)
	var icon := ICON if not disabled else Color(ICON, 0.35)
	match mode:
		Mode.END:
			_draw_play(centre, r * 0.42, icon)
		Mode.NEXT:
			_draw_next(centre + Vector2(0, -absf(sin(_time * 4.0)) * r * 0.16), r * 0.42, icon)
		Mode.SKIPPING:
			_draw_pause(centre, r * 0.4, icon)
		Mode.WAITING:
			_draw_clock(centre, r * 0.48, icon)
	var caption := _caption()
	var font := get_theme_default_font()
	var font_size := 16
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(size.x - DIAMETER - 8 - width, DIAMETER / 2 + 6)  # Left of the circle, level with it.
	draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, rim if not disabled else Color(rim, 0.4))


func _caption() -> String:
	match mode:
		Mode.NEXT:
			return "Next"
		Mode.SKIPPING:
			return "Pause"
		Mode.WAITING:
			return "Waiting (%d)" % waiting_count if waiting_count > 0 else "Waiting"
	return "End Turn"


func _draw_play(c: Vector2, s: float, color: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(-s * 0.7, -s), c + Vector2(s * 1.05, 0), c + Vector2(-s * 0.7, s)])
	draw_colored_polygon(pts, color)


## A clock face whose minute hand goes round (once every 4 seconds): we're
## waiting on other players.
func _draw_clock(c: Vector2, s: float, color: Color) -> void:
	var width := s * 0.14
	draw_arc(c, s, 0, TAU, 48, color, width, true)
	for i in 4:  # Ticks at 12, 3, 6 and 9.
		var d := Vector2.UP.rotated(TAU * i / 4.0)
		draw_line(c + d * s * 0.72, c + d * s * 0.88, color, width * 0.8, true)
	draw_line(c, c + Vector2.UP.rotated(TAU / 3.0) * s * 0.42, color, width, true)  # Hour hand, at 4.
	draw_line(c, c + Vector2.UP.rotated(_time * TAU / 4.0) * s * 0.7, color, width * 0.75, true)
	draw_circle(c, width * 0.7, color)


func _draw_pause(c: Vector2, s: float, color: Color) -> void:
	var w := s * 0.55
	draw_rect(Rect2(c + Vector2(-s * 0.8, -s), Vector2(w, s * 2)), color)
	draw_rect(Rect2(c + Vector2(s * 0.8 - w, -s), Vector2(w, s * 2)), color)


## An arch (an upside-down U - the "n" shape) ending in an arrowhead on the
## right, pointing down: "on to the next thing".
func _draw_next(c: Vector2, s: float, color: Color) -> void:
	var width := s * 0.32
	var arch_c := c + Vector2(0, s * 0.15)
	var arch_r := s * 0.75
	var pts := PackedVector2Array([arch_c + Vector2(-arch_r, s * 0.6)])  # Left foot.
	for i in 17:
		var a := PI + PI * i / 16.0  # Over the top, left to right.
		pts.append(arch_c + Vector2(cos(a), sin(a)) * arch_r)
	pts.append(arch_c + Vector2(arch_r, s * 0.35))  # Down to the arrowhead.
	draw_polyline(pts, color, width, true)
	var tip := arch_c + Vector2(arch_r, s * 0.85)
	var head := PackedVector2Array([tip, tip + Vector2(-s * 0.48, -s * 0.55), tip + Vector2(s * 0.48, -s * 0.55)])
	draw_colored_polygon(head, color)
