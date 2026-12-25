extends Control

# Candidate playable V1 scene; domain and storage remain in FarmGame.
const GAME = preload("res://src/application/farm_game.gd")
const CATALOG = preload("res://src/domain/farm_catalog.gd")
const FARM = preload("res://src/domain/farm_state.gd")
const CANVAS = preload("res://src/presentation/v1_farm_canvas.gd")
const LEADERBOARD = preload("res://src/adapters/online/leaderboard_port.gd")
const NAMES: Dictionary = {
    "dog": "Cachorro",
    "capybara": "Capivara",
    "chicken": "Galinha",
    "corn": "Milho",
    "tomato": "Tomate",
    "carrot": "Cenoura",
    "fruit": "Frutífera"
}
const SLOT_NAMES: Dictionary = {
    "active": "Fazenda", "nursery": "Berçário", "reserve": "Reserva", "memorial": "Memória"
}

var _game: MaricaFarmGame
var _state: Dictionary = {}
var _selected: String = "founder"
var _plot: String = "0"
var _crop_kind: String = "corn"
var _canvas: MaricaV1FarmCanvas
var _header: Label
var _feedback: Label
var _pet_info: Label
var _crop_info: Label
var _farm_info: Label
var _pet_list: OptionButton
var _mate_list: OptionButton
var _seed_list: OptionButton
var _plot_list: OptionButton
var _tabs: TabContainer
var _actions: Array[Button] = []


func _ready() -> void:
    get_tree().root.content_scale_size = Vector2i(480, 844)
    get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    _build_ui()
    _game = GAME.new(
        "user://marica-farm-v2.json", func() -> float: return Time.get_unix_time_from_system()
    )
    var loaded: Dictionary = _game.open()
    if not loaded.get("ok", false):
        _feedback.text = "Save protegido: " + str(loaded.get("error", "Falha"))
        for button in _actions:
            button.disabled = true
        return
    _state = _game.snapshot()
    _render()
    print("MARICA_V1_SCENE_READY")
    var timer: Timer = Timer.new()
    timer.wait_time = 30
    timer.timeout.connect(_refresh)
    add_child(timer)
    timer.start()
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__MARICA_V1_GODOT_READY = true")
        resized.connect(_publish_web_observation)


func _build_ui() -> void:
    theme = Theme.new()
    theme.default_font_size = 16
    var background: ColorRect = ColorRect.new()
    background.color = Color("#172d25")
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)
    var margin: MarginContainer = MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 8)
    add_child(margin)
    var main: VBoxContainer = VBoxContainer.new()
    main.add_theme_constant_override("separation", 8)
    margin.add_child(main)
    _header = Label.new()
    _header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _header.add_theme_font_size_override("font_size", 20)
    main.add_child(_header)
    _canvas = CANVAS.new()
    _canvas.custom_minimum_size = Vector2(0, 180)
    _canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _canvas.size_flags_stretch_ratio = 1.0
    _canvas.pet_selected.connect(_select_pet)
    _canvas.plot_selected.connect(_select_plot)
    main.add_child(_canvas)
    var zoom: HBoxContainer = HBoxContainer.new()
    main.add_child(zoom)
    _button(zoom, "−", func() -> void: _canvas.zoom_by(-0.2), false)
    _button(zoom, "+", func() -> void: _canvas.zoom_by(0.2), false)
    _button(zoom, "Salvar", func() -> void: _execute("save"), true)
    _feedback = Label.new()
    _feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _feedback.custom_minimum_size.y = 27
    main.add_child(_feedback)
    _tabs = TabContainer.new()
    _tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _tabs.size_flags_stretch_ratio = 1.05
    _tabs.custom_minimum_size.y = 220
    main.add_child(_tabs)
    _build_pet_tab()
    _build_crop_tab()
    _build_farm_tab()
    _build_town_tab()
    _tabs.tab_changed.connect(
        func(_index: int) -> void:
            if OS.has_feature("web") and not _state.is_empty():
                _publish_web_observation.call_deferred()
    )


func _tab(title: String) -> VBoxContainer:
    var scroll: ScrollContainer = ScrollContainer.new()
    scroll.name = title
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _tabs.add_child(scroll)
    var body: VBoxContainer = VBoxContainer.new()
    body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    body.add_theme_constant_override("separation", 7)
    scroll.add_child(body)
    return body


func _info(parent: Control) -> Label:
    var label: Label = Label.new()
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    parent.add_child(label)
    return label


func _button(parent: Control, title: String, callback: Callable, action: bool = true) -> void:
    var button: Button = Button.new()
    button.text = title
    button.custom_minimum_size.y = 54
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.pressed.connect(callback)
    parent.add_child(button)
    if action:
        _actions.append(button)


func _build_pet_tab() -> void:
    var body: VBoxContainer = _tab("Animais")
    _pet_list = OptionButton.new()
    _pet_list.custom_minimum_size.y = 54
    _pet_list.item_selected.connect(
        func(index: int) -> void: _select_pet(str(_pet_list.get_item_metadata(index)))
    )
    body.add_child(_pet_list)
    _pet_info = _info(body)
    var row: GridContainer = GridContainer.new()
    row.columns = 2
    body.add_child(row)
    _button(
        row, "Alimentar", func() -> void: _execute("feed", {"id": _selected, "kind": _crop_kind})
    )
    _button(row, "Higiene", func() -> void: _execute("care", {"id": _selected}))
    _button(row, "Carinho", func() -> void: _execute("interact", {"id": _selected}))
    _button(row, "Descansar", func() -> void: _execute("rest", {"id": _selected}))
    _button(row, "Ativar", func() -> void: _execute("activate", {"id": _selected}))
    _button(row, "Reserva", func() -> void: _execute("reserve", {"id": _selected}))

    _info(body).text = "Reprodução: adultos saudáveis, sem parentesco próximo."
    _mate_list = OptionButton.new()
    _mate_list.custom_minimum_size.y = 54
    body.add_child(_mate_list)
    _button(body, "Reproduzir", _breed)


func _breed() -> void:
    if _mate_list.selected >= 0:
        _execute(
            "breed",
            {"id": _selected, "mate": str(_mate_list.get_item_metadata(_mate_list.selected))}
        )


func _build_crop_tab() -> void:
    var body: VBoxContainer = _tab("Cultivos")
    _plot_list = OptionButton.new()
    for index in range(CATALOG.MAX_PLOTS):
        _plot_list.add_item("Canteiro " + str(index + 1))
    _plot_list.custom_minimum_size.y = 54
    _plot_list.item_selected.connect(func(index: int) -> void: _select_plot(str(index)))
    body.add_child(_plot_list)
    _seed_list = OptionButton.new()
    _seed_list.custom_minimum_size.y = 54
    for kind in CATALOG.CROPS:
        _seed_list.add_item(NAMES[kind])
        _seed_list.set_item_metadata(_seed_list.item_count - 1, kind)
    _seed_list.item_selected.connect(_select_kind)
    body.add_child(_seed_list)
    _crop_info = _info(body)
    var row: GridContainer = GridContainer.new()
    row.columns = 2
    body.add_child(row)
    _button(row, "Plantar", func() -> void: _execute("plant", {"plot": _plot, "kind": _crop_kind}))
    _button(row, "Colher", func() -> void: _execute("harvest", {"plot": _plot}))


func _build_farm_tab() -> void:
    var body: VBoxContainer = _tab("Fazenda")
    _farm_info = _info(body)
    _button(body, "Ampliar capacidade", func() -> void: _execute("expand"))
    _info(body).text = "As sucessoras aguardam no berçário ou na reserva. Ative-as na aba Animais."


func _build_town_tab() -> void:
    var body: VBoxContainer = _tab("Cidade")
    _info(body).text = "Mercado local"
    for species in CATALOG.ANIMALS:
        var kind: String = species
        _button(
            body,
            "Adotar %s · %s Coins" % [NAMES[kind], CATALOG.ANIMALS[kind]],
            func() -> void: _execute("adopt", {"kind": kind})
        )
    _button(
        body,
        "Comprar semente selecionada",
        func() -> void: _execute("buy_seed", {"kind": _crop_kind})
    )
    _button(
        body,
        "Comprar alimento selecionado",
        func() -> void: _execute("buy_food", {"kind": _crop_kind})
    )
    _info(body).text = "Veterinário"
    for treatment in ["basic", "advanced", "emergency"]:
        var kind: String = treatment
        var names: Dictionary = {
            "basic": "Básico · 10", "advanced": "Avançado · 30", "emergency": "Emergência · 75"
        }
        _button(
            body,
            names[kind] + " Coins",
            func() -> void: _execute("treat", {"id": _selected, "kind": kind})
        )
    _info(body).text = LEADERBOARD.new().submit({})["message"]


func _select_kind(index: int) -> void:
    _crop_kind = str(_seed_list.get_item_metadata(index))
    _render()


func _select_pet(id: String) -> void:
    _selected = id
    _tabs.current_tab = 0
    _render()


func _select_plot(id: String) -> void:
    _plot = id
    _tabs.current_tab = 1
    _render()


func _execute(action: String, args: Dictionary = {}) -> void:
    var result: Dictionary = _game.command(action, args)
    if not result.get("ok", false):
        _feedback.text = str(result.get("error", "Ação rejeitada"))
        return
    _state = _game.snapshot()
    _feedback.text = str(result.get("message", ""))
    _render()


func _refresh() -> void:
    _execute("refresh")


func _render() -> void:
    if _state.is_empty():
        return
    var farm: Dictionary = _state["farm"]
    _header.text = (
        "Maricá · Fazenda  |  %d Coins  ·  Nv. %d"
        % [int(farm["coins"]), CATALOG.level(int(farm["reputation"]))]
    )
    _pet_list.clear()
    var ids: Array = _state["pets"].keys()
    ids.sort()
    if not _state["pets"].has(_selected) and not ids.is_empty():
        _selected = ids[0]
    for id in ids:
        var profile: Dictionary = farm["animal_profiles"][id]
        _pet_list.add_item(
            (
                "%s G%d · %s"
                % [
                    NAMES[profile["species"]],
                    int(_state["pets"][id]["pedigree"]["generation"]),
                    SLOT_NAMES[profile["slot"]]
                ]
            )
        )
        _pet_list.set_item_metadata(_pet_list.item_count - 1, id)
        if id == _selected:
            _pet_list.select(_pet_list.item_count - 1)
    _mate_list.clear()
    for id in ids:
        if id == _selected or farm["animal_profiles"][id]["slot"] != "active":
            continue
        _mate_list.add_item(NAMES[farm["animal_profiles"][id]["species"]] + " · " + str(id))
        _mate_list.set_item_metadata(_mate_list.item_count - 1, id)
    _render_pet(farm)
    _render_crops(farm)
    _farm_info.text = (
        (
            "Vagas ativas: %s/%s\nBerçário: %s · Reserva: %s · Memórias: %s\n"
            + "Reputação: %s | Próxima expansão: %s Coins"
        )
        % [
            FARM.count_slot(farm, "active"),
            CATALOG.capacity(int(farm["expansions"])),
            FARM.count_slot(farm, "nursery"),
            FARM.count_slot(farm, "reserve"),
            FARM.count_slot(farm, "memorial"),
            int(farm["reputation"]),
            CATALOG.expansion_price(int(farm["expansions"]))
        ]
    )
    _canvas.update_state(_state, _selected, _plot)
    if OS.has_feature("web"):
        _publish_web_observation.call_deferred()


# Observability only: no commands, raw save, or authoritative ranking exposure.
func _publish_web_observation() -> void:
    await get_tree().process_frame
    await get_tree().process_frame
    var farm: Dictionary = _state["farm"]
    var view: Vector2 = size
    if view.x <= 0 or view.y <= 0:
        return
    var targets: Dictionary = {}
    for button in _actions:
        if button.is_visible_in_tree():
            var center: Vector2 = button.get_global_rect().get_center() / view
            targets[button.text] = [center.x, center.y]
    var tab_bar: TabBar = _tabs.get_tab_bar()
    for index in range(tab_bar.tab_count):
        var rect: Rect2 = tab_bar.get_tab_rect(index)
        var center: Vector2 = (tab_bar.global_position + rect.get_center()) / view
        targets[tab_bar.get_tab_title(index)] = [center.x, center.y]
    var observation: Dictionary = {
        "viewport": [view.x, view.y],
        "revision": _state["revision"],
        "plots": farm["plots"].size(),
        "coins": farm["coins"],
        "active": FARM.count_slot(farm, "active"),
        "tab": _tabs.current_tab,
        "controls": targets
    }
    JavaScriptBridge.eval("window.__MARICA_V1_QA = " + JSON.stringify(observation))


func _render_pet(farm: Dictionary) -> void:
    if not _state["pets"].has(_selected):
        _pet_info.text = "Adote um animal na cidade."
        return
    var pet: Dictionary = _state["pets"][_selected]
    var profile: Dictionary = farm["animal_profiles"][_selected]
    var care: Dictionary = pet["careState"]
    var stage: Dictionary = {"juvenile": "Filhote", "adult": "Adulto", "senior": "Idoso"}
    var health: Dictionary = {
        "healthy": "Saudável",
        "neglected": "Precisa de cuidado",
        "sick": "Doente",
        "critical": "Crítico"
    }
    if profile["slot"] == "memorial":
        _pet_info.text = (
            "Sua história continua nas duas sucessoras. Linhagem: "
            + str(pet["pedigree"]["lineageId"])
        )
        return
    _pet_info.text = (
        (
            "%s · %s · %s\nFome %d%% · Higiene %d%%\n"
            + "Carinho %d%% · Energia %d%%\nAlimento: %s (%d) · Geração %d"
        )
        % [
            stage[pet["lifecycle"]["stage"]],
            health[pet["healthState"]["status"]],
            profile["sex"],
            care["hunger"] * 100,
            care["hygiene"] * 100,
            care["affection"] * 100,
            care["energy"] * 100,
            NAMES[_crop_kind],
            int(farm["inventory"][_crop_kind]),
            int(pet["pedigree"]["generation"])
        ]
    )


func _render_crops(farm: Dictionary) -> void:
    _plot_list.select(int(_plot))
    var info: String = "Canteiro livre"
    if farm["plots"].has(_plot):
        var crop: Dictionary = farm["plots"][_plot]
        var stage: int = CATALOG.stage(crop["kind"], crop["planted_at"], _state["last_observed_at"])
        info = (
            NAMES[crop["kind"]]
            + " · "
            + ["Semente", "Broto", "Crescendo", "Pronto para colher"][stage]
        )
    _crop_info.text = (
        "%s\n%s — sementes %d · alimentos %d"
        % [
            info,
            NAMES[_crop_kind],
            int(farm["seeds"][_crop_kind]),
            int(farm["inventory"][_crop_kind])
        ]
    )
