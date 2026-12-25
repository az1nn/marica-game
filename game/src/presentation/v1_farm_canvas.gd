class_name MaricaV1FarmCanvas
extends Control

signal pet_selected(pet_id: String)
signal plot_selected(plot_id: String)

const CATALOG = preload("res://src/domain/farm_catalog.gd")
const LAYOUT = preload("res://src/domain/farm_layout.gd")
const DOG = preload("res://assets/arch_probes/S01_A01_v4_original.png")
const TERRAIN: Array[Color] = [
    Color("#578c54"), Color("#c7ad78"), Color("#81533e"), Color("#779b72")
]

var _state: Dictionary = {}
var _selected: String = ""
var _plot: String = "0"
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _drag_start: Vector2 = Vector2.ZERO
var _last: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _gesture: bool = false
var _pets: Dictionary = {}
var _plots: Dictionary = {}


func _ready() -> void:
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    mouse_filter = Control.MOUSE_FILTER_STOP
    clip_contents = true
    resized.connect(queue_redraw)


func update_state(state: Dictionary, pet_id: String, plot_id: String) -> void:
    _state = state.duplicate(true)
    _selected = pet_id
    _plot = plot_id
    queue_redraw()


func zoom_by(amount: float) -> void:
    _zoom = clampf(_zoom + amount, 1.0, 2.0)
    _clamp_pan()
    queue_redraw()


func _unit() -> float:
    return maxf(8.0, minf(size.x / 12.4, size.y / 8.0)) * _zoom


func _iso(x: float, y: float) -> Vector2:
    var unit: float = _unit()
    return (
        Vector2(size.x / 2.0, size.y / 2.0 - 2.7 * unit)
        + _pan
        + Vector2((x - y - 1.0) * unit * 0.5, (x + y) * unit * 0.25)
    )


func _diamond(center: Vector2, fill: Color, edge: Color) -> void:
    var u: float = _unit()
    var vertices: PackedVector2Array = PackedVector2Array(
        [
            center + Vector2(0, -u / 4),
            center + Vector2(u / 2, 0),
            center + Vector2(0, u / 4),
            center + Vector2(-u / 2, 0)
        ]
    )
    draw_colored_polygon(vertices, fill)
    vertices.append(vertices[0])
    draw_polyline(vertices, edge, 1.0)


func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO, size), Color("#284735"))
    if _state.is_empty():
        return
    _pets.clear()
    _plots.clear()
    var tiles: Array = LAYOUT.build()["tiles"]
    for y in range(10):
        for x in range(12):
            var kind: int = tiles[y][x]
            var color: Color = TERRAIN[kind].darkened(0.04 * ((x + y) % 2))
            var center: Vector2 = _iso(x, y)
            _diamond(center, color, color.darkened(0.10))
            if kind == LAYOUT.PLOT:
                _draw_crop(center, str((y - 1) * 3 + x - 1))
    _draw_shed(_iso(9, 2))
    _draw_animals()


func _draw_crop(center: Vector2, plot_id: String) -> void:
    var u: float = _unit()
    _plots[plot_id] = center
    var farm: Dictionary = _state["farm"]
    if plot_id == _plot:
        _diamond(center, Color("#a46a43"), Color("#ffe1a4"))
    if not farm["plots"].has(plot_id):
        return
    var crop: Dictionary = farm["plots"][plot_id]
    var stage: int = CATALOG.stage(crop["kind"], crop["planted_at"], _state["last_observed_at"])
    var height: float = u * (0.15 + stage * 0.10)
    draw_rect(
        Rect2(center - Vector2(u * 0.04, height), Vector2(u * 0.08, height)), Color("#304e2e")
    )
    draw_rect(
        Rect2(center - Vector2(u * 0.13, height), Vector2(u * 0.26, u * 0.14)), Color("#91bd58")
    )
    if stage == 3:
        var fruit: Color = Color("#e7b650")
        if crop["kind"] == "tomato" or crop["kind"] == "fruit":
            fruit = Color("#d86950")
        elif crop["kind"] == "carrot":
            fruit = Color("#ed944b")
        draw_rect(
            Rect2(center - Vector2(u * 0.08, height + u * 0.06), Vector2(u * 0.16, u * 0.16)), fruit
        )


func _draw_shed(center: Vector2) -> void:
    var u: float = _unit()
    var level: int = _state["farm"]["expansions"]
    var height: float = u * (0.9 + 0.12 * level)
    draw_rect(Rect2(center - Vector2(u * 0.65, height), Vector2(u * 1.3, height)), Color("#dfc58b"))
    var roof: PackedVector2Array = PackedVector2Array(
        [
            center + Vector2(-u * 0.8, -height),
            center + Vector2(0, -height - u * 0.5),
            center + Vector2(u * 0.8, -height)
        ]
    )
    draw_colored_polygon(roof, Color("#ad5d42"))
    draw_rect(
        Rect2(center - Vector2(u * 0.18, height * 0.6), Vector2(u * 0.36, height * 0.6)),
        Color("#77503d")
    )
    draw_rect(
        Rect2(center - Vector2(-u * 0.26, height * 0.65), Vector2(u * 0.20, u * 0.20)),
        Color("#608c98")
    )


func _draw_animals() -> void:
    var ids: Array = _state["farm"]["animal_profiles"].keys()
    ids.sort()
    var index: int = 0
    for id in ids:
        var profile: Dictionary = _state["farm"]["animal_profiles"][id]
        if profile["slot"] != "active":
            continue
        var point: Vector2 = _iso(4 + index % 5, 6 + floori(index / 5.0))
        _draw_animal(id, profile["species"], point)
        index += 1


func _draw_animal(id: String, species: String, point: Vector2) -> void:
    var u: float = _unit()
    var width: float = u * 0.94
    var box: Rect2 = Rect2(point - Vector2(width / 2, width), Vector2(width, width))
    _pets[id] = box.grow(5)
    draw_circle(point, u * 0.34, Color("#304c35"))
    if _selected == id:
        draw_arc(point, u * 0.4, 0, TAU, 32, Color("#ffe0a2"), 2.0)
    if species == "dog":
        var ratio: float = float(DOG.get_width()) / DOG.get_height()
        draw_texture_rect(
            DOG,
            Rect2(point - Vector2(width * ratio / 2, width), Vector2(width * ratio, width)),
            false
        )
        return
    # Original technical pixel silhouettes. NOT approved production sprite assets.
    var pixel: float = width / 12.0
    var body: Color = Color("#a47e56") if species == "capybara" else Color("#e8dbb1")
    var origin: Vector2 = point - Vector2(pixel * 5, pixel * 8)
    draw_rect(Rect2(origin + Vector2(pixel, pixel * 3), Vector2(pixel * 9, pixel * 5)), body)
    draw_rect(
        Rect2(origin + Vector2(pixel * 7, pixel), Vector2(pixel * 4, pixel * 5)),
        body.lightened(0.12)
    )
    draw_rect(
        Rect2(origin + Vector2(pixel * 9, pixel * 2), Vector2(pixel, pixel)), Color("#312d2b")
    )
    draw_rect(
        Rect2(origin + Vector2(pixel * 2, pixel * 8), Vector2(pixel * 2, pixel)), Color("#654c36")
    )
    draw_rect(
        Rect2(origin + Vector2(pixel * 7, pixel * 8), Vector2(pixel * 2, pixel)), Color("#654c36")
    )
    if species == "chicken":
        draw_rect(
            Rect2(origin + Vector2(pixel * 8, 0), Vector2(pixel * 2, pixel)), Color("#bf4d4a")
        )
        draw_rect(
            Rect2(origin + Vector2(pixel * 11, pixel * 3), Vector2(pixel * 2, pixel)),
            Color("#e3a03c")
        )


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mouse: InputEventMouseButton = event
        if mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
            zoom_by(0.15)
        elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
            zoom_by(-0.15)
        elif mouse.button_index == MOUSE_BUTTON_LEFT:
            if mouse.pressed:
                _begin(mouse.position)
            else:
                _end(mouse.position)
        accept_event()
    elif event is InputEventMouseMotion and _gesture:
        _move_pointer(event.position)
        accept_event()


func _begin(position: Vector2) -> void:
    _gesture = true
    _dragging = false
    _drag_start = position
    _last = position


func _move_pointer(position: Vector2) -> void:
    if position.distance_to(_drag_start) > 10.0:
        _dragging = true
    if _dragging:
        _pan += position - _last
        _clamp_pan()
        queue_redraw()
    _last = position


func _end(position: Vector2) -> void:
    if _gesture and not _dragging and position.distance_to(_drag_start) <= 10.0:
        _select(position)
    _gesture = false


func _clamp_pan() -> void:
    var limit: Vector2 = size * (_zoom - 1.0) * 0.6
    _pan = _pan.clamp(-limit, limit)


func _select(position: Vector2) -> void:
    for pet_id in _pets:
        if _pets[pet_id].has_point(position):
            pet_selected.emit(pet_id)
            return
    for plot_id in _plots:
        if position.distance_to(_plots[plot_id]) < _unit() * 0.35:
            plot_selected.emit(plot_id)
            return
