extends SceneTree

const GAME = preload("res://src/application/farm_game.gd")
const V2 = preload("res://src/adapters/local/farm_save_v2.gd")
const STORE = preload("res://src/adapters/local/save_store.gd")
const CATALOG = preload("res://src/domain/farm_catalog.gd")
const FARM = preload("res://src/domain/farm_state.gd")
const LEADERBOARD = preload("res://src/adapters/online/leaderboard_port.gd")

var _now: float = 1000.0
var _failed: int = 0
var _path: String = ""
var _legacy: String = ""


func _initialize() -> void:
    _path = "user://v1-e2e-%s.json" % Time.get_ticks_usec()
    _legacy = _path + ".v1"
    _run.call_deferred()


func _run() -> void:
    var game: MaricaFarmGame = GAME.new(_path, _clock)
    if not _must(game.open(_legacy), "create profile"):
        _finish()
        return
    _check(game.snapshot()["pets"]["founder"]["soulbound"], "soulbound founder")
    _check(CATALOG.INITIAL_CROPS.size() == 3 and CATALOG.ANIMALS.size() == 3, "initial roster")
    _check(FARM.count_slot(game.snapshot()["farm"], "active") == 1, "one initial founder")
    _check(CATALOG.capacity(0) == 4, "initial capacity four")
    _check(not game.command("reserve", {"id": "founder"})["ok"], "cannot reserve founder")
    _check(not game.command("plant", {"plot": "0", "kind": "fruit"})["ok"], "fruit gated")
    _crops(game)
    _progression(game)
    _succession(game)
    _validation(game)
    _migration()
    _breeding()
    _finish()


func _crops(game: MaricaFarmGame) -> void:
    for i in range(3):
        _must(game.command("plant", {"plot": str(i), "kind": CATALOG.INITIAL_CROPS[i]}), "plant")
    var before: Dictionary = game.snapshot()
    _check(not game.command("harvest", {"plot": "0"})["ok"], "early harvest rejected")
    _check(game.snapshot() == before, "rejected command does not mutate snapshot")
    _now += 21600
    var reloaded: MaricaFarmGame = GAME.new(_path, _clock)
    _must(reloaded.open(_legacy), "offline restart")
    for i in range(3):
        var kind: String = CATALOG.INITIAL_CROPS[i]
        _check(CATALOG.stage(kind, 1000, _now) == 3, "offline ready " + kind)
    _must(game.open(_legacy), "reload optimistic revision")
    for i in range(3):
        _must(game.command("harvest", {"plot": str(i)}), "harvest")
    _check(game.snapshot()["farm"]["inventory"]["corn"] == 5, "harvest inventory")
    _must(game.command("feed", {"id": "founder", "kind": "corn"}), "feed harvested crop")
    _check(game.snapshot()["pets"]["founder"]["careState"]["hunger"] < 0.01, "feed affects hunger")
    _check(game.snapshot()["farm"]["inventory"]["corn"] == 4, "consume once")


func _progression(game: MaricaFarmGame) -> void:
    _must(game.command("expand"), "expand")
    _check(CATALOG.capacity(int(game.snapshot()["farm"]["expansions"])) == 6, "expanded capacity")
    _must(game.command("buy_seed", {"kind": "fruit"}), "fruit unlocked")
    _must(game.command("plant", {"plot": "8", "kind": "fruit"}), "expanded fruit tree")
    _must(game.command("adopt", {"kind": "chicken"}), "adopt chicken")
    for cycle in range(5):
        for i in range(3):
            var kind: String = CATALOG.INITIAL_CROPS[i]
            _must(game.command("buy_seed", {"kind": kind}), "buy seed")
            _must(game.command("plant", {"plot": str(i), "kind": kind}), "cycle plant")
        _now += 21600
        _must(game.refresh(), "cycle refresh")
        for i in range(3):
            _must(game.command("harvest", {"plot": str(i)}), "cycle harvest")
        # Sustained care avoids losing active pets just because the test skips hours.
        for id in game.snapshot()["pets"]:
            if game.snapshot()["farm"]["animal_profiles"][id]["slot"] == "active":
                _must(game.command("care", {"id": id}), "hygiene")
                _must(game.command("rest", {"id": id}), "rest")
                _must(game.command("interact", {"id": id}), "affection")
                _must(game.command("feed", {"id": id, "kind": "carrot"}), "feed")
    _must(game.command("harvest", {"plot": "8"}), "fruit harvest")
    _check(game.snapshot()["farm"]["plots"].has("8"), "fruit tree regrows")
    _must(game.command("adopt", {"kind": "capybara"}), "adopt capybara")
    var species: Dictionary = {}
    for item in game.snapshot()["farm"]["animal_profiles"].values():
        species[item["species"]] = true
    _check(species.size() == 3, "all species in save")


func _succession(game: MaricaFarmGame) -> void:
    _now += 6.0 * 86400.0
    _must(game.refresh(), "offline neglect and succession")
    var doc: Dictionary = game.snapshot()
    _check(doc["succession_events"].has("founder"), "founder succession")
    for parent in doc["succession_events"]:
        var ids: Array = doc["succession_events"][parent]["successor_ids"]
        _check(ids.size() == 2 and ids[0] != ids[1], "exactly two successors")
        for id in ids:
            _check(not doc["pets"][id]["soulbound"], "children are not soulbound")
            _check(doc["pets"][id]["pedigree"]["parentPetIds"] == [parent], "direct parent")
    _check(FARM.count_slot(doc["farm"], "nursery") <= 4, "bounded nursery")
    var unchanged: Dictionary = game.snapshot()
    _must(game.refresh(), "same clock")
    _check(game.snapshot() == unchanged, "same clock replay no extra revision or children")
    _now -= 100
    _must(game.refresh(), "rollback")
    _check(game.snapshot() == unchanged, "wall-clock rollback safe")
    _now += 100
    var ids: Array = doc["succession_events"]["founder"]["successor_ids"]
    _must(game.command("activate", {"id": ids[0]}), "activate successor")
    _now += 6.0 * 86400.0
    _must(game.refresh(), "second generation")
    _check(game.snapshot()["succession_events"].has(ids[0]), "second generation persisted")
    var reloaded: MaricaFarmGame = GAME.new(_path, _clock)
    _must(reloaded.open(_legacy), "restart after succession")
    _check(_wire(reloaded.snapshot()) == _wire(game.snapshot()), "restart exact document")


func _validation(game: MaricaFarmGame) -> void:
    var malformed: Dictionary = game.snapshot()
    malformed["farm"]["coins"] = -1
    _check(not V2.validate(malformed)["ok"], "negative wallet rejected")
    malformed = game.snapshot()
    malformed["farm"]["plots"]["999"] = {"kind": "corn", "planted_at": _now}
    _check(not V2.validate(malformed)["ok"], "invalid plot rejected")
    var first: Dictionary = game.snapshot()
    var failed: MaricaFarmGame = GAME.new(
        _path, _clock, func(stage: String) -> bool: return stage == "after_temp"
    )
    _must(failed.open(_legacy), "open fault-injection store")
    _check(not failed.command("buy_seed", {"kind": "corn"})["ok"], "interrupted write rejected")
    var recovered: Dictionary = STORE.new(_path, Callable(), V2.validate).load()
    _check(
        recovered["ok"] and _wire(recovered["snapshot"]) == _wire(first),
        "primary remains committed"
    )
    _check(
        not LEADERBOARD.new().submit({"score": 999999})["ok"], "arbitrary client score not accepted"
    )


func _migration() -> void:
    var fixture: Dictionary = JSON.parse_string(
        FileAccess.get_file_as_string("res://tests/fixtures/save_v1_founder.json")
    )
    var migrated: Dictionary = V2.migrate_v1(fixture)
    if _must(migrated, "V1 to V2 migration"):
        _check(migrated["document"]["pets"] == fixture["pets"], "migration preserves pet state")
        _check(migrated["document"]["schema_version"] == 2, "version 2")
        _check(fixture["schema_version"] == 1, "source untouched")


func _breeding() -> void:
    var path: String = _path + ".breed"
    var initial: Dictionary = GAME._fresh(_now)
    var second: Dictionary = GAME._new_pet("father", false)
    initial["pets"]["father"] = second["pet"].to_snapshot()
    initial["farm"]["animal_profiles"]["father"] = FARM.profile("dog", "M", "active", _now)
    for id in initial["pets"]:
        initial["pets"][id]["lifecycle"]["stage"] = "adult"
        initial["farm"]["animal_profiles"][id]["age_seconds"] = CATALOG.LIFE_SECONDS / 3.0
        initial["farm"]["animal_profiles"][id]["born_at"] = maxf(
            0.0, _now - CATALOG.LIFE_SECONDS / 3.0
        )
    if _must(
        STORE.new(path, Callable(), V2.validate).save(initial, -1, _clock), "breeding fixture"
    ):
        var game: MaricaFarmGame = GAME.new(path, _clock)
        _must(game.open(_legacy), "breeding open")
        var result: Dictionary = game.command("breed", {"id": "founder", "mate": "father"})
        if _must(result, "adult unrelated opposite-sex pair"):
            var doc: Dictionary = game.snapshot()
            var id: String = doc["farm"]["breeding_events"].keys()[0]
            _check(
                doc["pets"][id]["pedigree"]["parentPetIds"] == ["founder", "father"], "two parents"
            )
            _check(MaricaBreeding.related(doc["pets"], id, "father"), "paternal relatedness")
            _check(not game.command("breed", {"id": "founder", "mate": "father"})["ok"], "cooldown")
            _must(game.command("activate", {"id": id}), "activate bred child")
            _now += 6.0 * 86400.0
            _must(game.refresh(), "bred child's succession")
            doc = game.snapshot()
            _check(doc["succession_events"].has(id), "bred child has successors")
            if doc["succession_events"].has(id):
                _check(
                    (
                        doc["succession_events"][id]["parent_snapshot"]["pedigree"]["parentPetIds"]
                        == ["founder", "father"]
                    ),
                    "frozen dual-parent ancestry"
                )
            var reloaded: MaricaFarmGame = GAME.new(path, _clock)
            _must(reloaded.open(_legacy), "dual-parent restart")
            _check(_wire(reloaded.snapshot()) == _wire(doc), "dual-parent round-trip")
    for suffix in ["", ".bak", ".tmp", ".bak.tmp", ".restore.tmp"]:
        if FileAccess.file_exists(path + suffix):
            DirAccess.remove_absolute(path + suffix)


func _wire(value: Variant) -> Variant:
    return JSON.parse_string(JSON.stringify(value))


func _check(value: bool, label: String) -> void:
    if not value:
        _failed += 1
        push_error("MARICA_V1_E2E_FAIL " + label)


func _must(result: Dictionary, label: String) -> bool:
    var ok: bool = result.get("ok", false)
    _check(ok, label + " " + str(result.get("error", "")))
    return ok


func _clock() -> float:
    return _now


func _finish() -> void:
    for suffix in ["", ".bak", ".tmp", ".bak.tmp", ".restore.tmp"]:
        if FileAccess.file_exists(_path + suffix):
            DirAccess.remove_absolute(_path + suffix)
    if _failed == 0:
        print("MARICA_V1_E2E_PASS")
    quit(0 if _failed == 0 else 1)
