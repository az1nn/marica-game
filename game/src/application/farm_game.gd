class_name MaricaFarmGame
extends RefCounted

# SPEC-004: application boundary. Each command is validated and persisted atomically.
const STORE = preload("res://src/adapters/local/save_store.gd")
const V2 = preload("res://src/adapters/local/farm_save_v2.gd")
const FARM = preload("res://src/domain/farm_state.gd")
const CATALOG = preload("res://src/domain/farm_catalog.gd")
const PET = preload("res://src/domain/pet.gd")
const LIFE = preload("res://src/domain/lifecycle.gd")
const SUCCESSION = preload("res://src/domain/succession.gd")
const TIME = preload("res://src/domain/simulation_time.gd")
const BREEDING = preload("res://src/domain/breeding.gd")

var _store: MaricaLocalSaveStore
var _clock: Callable
var _document: Dictionary = {}


func _init(path: String, clock: Callable, fault: Callable = Callable()) -> void:
    _store = STORE.new(path, fault, V2.validate)
    _clock = clock


func open(legacy_path: String = "user://marica-save-v1.json") -> Dictionary:
    var loaded: Dictionary = _store.load()
    if not loaded.get("ok", false):
        return loaded
    if loaded.get("found", false):
        _document = loaded["snapshot"]
        return refresh()
    return _open_new(legacy_path)


func _open_new(legacy_path: String) -> Dictionary:
    var legacy: Dictionary = STORE.new(legacy_path).load()
    if not legacy.get("ok", false):
        return legacy
    var observed: Dictionary = TIME.observe(_clock, 0)
    if not observed.get("ok", false):
        return observed
    var now: float = observed["observation"]["logicalNow"]
    var candidate: Dictionary = _fresh(now)
    if legacy.get("found", false):
        var migrated: Dictionary = V2.migrate_v1(legacy["snapshot"])
        if not migrated.get("ok", false):
            return migrated
        candidate = migrated["document"]
    var saved: Dictionary = _commit(candidate, -1, float(candidate["last_observed_at"]))
    if not saved.get("ok", false):
        return saved
    return refresh()


func snapshot() -> Dictionary:
    return _document.duplicate(true)


func refresh() -> Dictionary:
    return command("refresh")


func command(action: String, arguments: Dictionary = {}) -> Dictionary:
    if _document.is_empty():
        return _fail("Abra a fazenda primeiro")
    var next: Dictionary = _document.duplicate(true)
    var clock: Dictionary = TIME.observe(_clock, next["last_observed_at"])
    if not clock.get("ok", false):
        return clock
    var now: float = clock["observation"]["logicalNow"]
    var advanced: Dictionary = _advance(next, now)
    if not advanced.get("ok", false):
        return advanced
    var result: Dictionary = _apply(next, action, arguments, now)
    if not result.get("ok", false):
        return result
    if next == _document:
        return {"ok": true, "snapshot": snapshot(), "message": result.get("message", "")}
    var saved: Dictionary = _commit(next, int(_document["revision"]), now)
    if saved.get("ok", false):
        saved["message"] = result.get("message", "")
    return saved


func _commit(next: Dictionary, revision: int, now: float) -> Dictionary:
    var saved: Dictionary = _store.save(next, revision, func() -> float: return now)
    if saved.get("ok", false):
        _document = saved["snapshot"]
    return saved


static func _fresh(now: float) -> Dictionary:
    var item: Dictionary = _new_pet("founder", true)
    var farm: Dictionary = FARM.initial()
    farm["animal_profiles"]["founder"] = FARM.profile("dog", "F", "active", now)
    return {
        "schema_version": 2,
        "revision": 0,
        "last_observed_at": now,
        "pets": {"founder": item["pet"].to_snapshot()},
        "succession_events": {},
        "farm": farm,
    }


static func _new_pet(pet_id: String, soulbound: bool) -> Dictionary:
    return PET.create_composite(
        pet_id,
        {
            "lineageId": "lineage-" + pet_id,
            "generation": 0,
            "founderPetId": pet_id,
            "parentPetIds": []
        },
        null,
        {"speed": 0.3, "resilience": 0.4},
        null,
        null,
        soulbound,
        0.0
    )


static func _advance(doc: Dictionary, now: float) -> Dictionary:
    var previous: float = doc["last_observed_at"]
    var elapsed: float = now - previous
    doc["last_observed_at"] = now
    var profiles: Dictionary = doc["farm"]["animal_profiles"]
    # Iterate the previous roster only. New successors enter nursery/reserve, never
    # cascade through unbounded offline generations during one observation.
    var ids: Array = doc["pets"].keys()
    ids.sort()
    for pet_id in ids:
        var result: Dictionary = _ok()
        if profiles[pet_id]["slot"] == "active":
            result = _advance_pet(doc, pet_id, elapsed)
        elif profiles[pet_id]["slot"] == "memorial" and not doc["succession_events"].has(pet_id):
            var restored: Dictionary = PET.from_snapshot(doc["pets"][pet_id])
            if not restored.get("ok", false):
                return restored
            result = _succeed(doc, restored["pet"])
        if not result.get("ok", false):
            return result
    return _ok()


static func _advance_pet(doc: Dictionary, pet_id: String, elapsed: float) -> Dictionary:
    var restored: Dictionary = PET.from_snapshot(doc["pets"][pet_id])
    if not restored.get("ok", false):
        return restored
    var pet: MaricaPet = restored["pet"]
    var profile: Dictionary = doc["farm"]["animal_profiles"][pet_id]
    # Lifespan step cap; care/health naturally terminate earlier after neglect.
    var available: float = elapsed + float(profile["pending_seconds"])
    var remaining: float = minf(
        floorf(available / 3600.0) * 3600.0,
        maxf(0.0, float(profile["life_seconds"]) - profile["age_seconds"])
    )
    profile["pending_seconds"] = fposmod(available, 3600.0)
    while remaining > 0.0 and pet.is_active():
        var step: float = minf(3600.0, remaining)
        var progressed: Dictionary = _age_step(pet, profile, step)
        if not progressed.get("ok", false):
            return progressed
        pet = progressed["pet"]
        remaining -= step
    doc["pets"][pet_id] = pet.to_snapshot()
    if not pet.is_active():
        return _succeed(doc, pet)
    return _ok()


static func _age_step(pet: MaricaPet, profile: Dictionary, seconds: float) -> Dictionary:
    var state: Dictionary = pet.to_snapshot()
    var care: Dictionary = state["careState"]
    var hours: float = seconds / 3600.0
    care["hunger"] = minf(1.0, care["hunger"] + hours / 24.0)
    care["hygiene"] = maxf(0.0, care["hygiene"] - hours / 36.0)
    care["affection"] = maxf(0.0, care["affection"] - hours / 48.0)
    care["energy"] = maxf(0.0, care["energy"] - hours / 30.0)
    var changed: Dictionary = pet.with_care_state(care)
    if not changed.get("ok", false):
        return changed
    pet = changed["pet"]
    changed = pet.advance_health(hours)
    if not changed.get("ok", false):
        return changed
    pet = changed["pet"]
    profile["age_seconds"] = minf(float(profile["life_seconds"]), profile["age_seconds"] + seconds)
    if not pet.is_active():
        return {"ok": true, "pet": pet}
    return _life_stage(pet, float(profile["age_seconds"]), float(profile["life_seconds"]))


static func _life_stage(pet: MaricaPet, age: float, lifespan: float) -> Dictionary:
    var state: Dictionary = pet.to_snapshot()["lifecycle"]
    var life: MaricaLifecycle = LIFE.new(state["stage"], "active", "")
    if age >= lifespan / 3.0 and state["stage"] == "juvenile":
        life = LIFE.advance(life, "adult")["lifecycle"]
    if age >= lifespan * 2.0 / 3.0 and life.to_snapshot()["stage"] == "adult":
        life = LIFE.advance(life, "senior")["lifecycle"]
    if age >= lifespan:
        life = LIFE.end_life(life, "natural")["lifecycle"]
    return pet.with_lifecycle(life)


static func _succeed(doc: Dictionary, pet: MaricaPet) -> Dictionary:
    var parent: String = pet.get_id()
    if doc["succession_events"].has(parent):
        return _ok()
    var farm: Dictionary = doc["farm"]
    var ids: Array[String] = [_allocate_id(doc), _allocate_id(doc)]
    var seed: int = int(farm["next_id"])
    var result: Dictionary = SUCCESSION.create_successors(pet, ids, seed)
    if not result.get("ok", false):
        return result
    var profile: Dictionary = farm["animal_profiles"][parent]
    profile["slot"] = "memorial"
    for child in result["successors"]:
        var id: String = child.get_id()
        var slot: String = "reserve"
        if FARM.count_slot(farm, "nursery") < CATALOG.NURSERY_CAPACITY:
            slot = "nursery"
        var sex: String = "F" if id == ids[0] else "M"
        doc["pets"][id] = child.to_snapshot()
        farm["animal_profiles"][id] = FARM.profile(
            profile["species"], sex, slot, float(doc["last_observed_at"])
        )
    doc["succession_events"][parent] = {
        "parent_snapshot": pet.to_snapshot(),
        "successor_ids": ids,
        "succession_seed": seed,
    }
    farm["reputation"] += 5
    return _ok()


static func _allocate_id(doc: Dictionary) -> String:
    var farm: Dictionary = doc["farm"]
    while true:
        var id: String = "pet-" + str(int(farm["next_id"]))
        farm["next_id"] += 1
        if not doc["pets"].has(id):
            return id
    return ""


static func _apply(doc: Dictionary, action: String, args: Dictionary, now: float) -> Dictionary:
    match action:
        "refresh", "save":
            return _ok("Fazenda salva")
        "feed", "care", "interact", "rest", "treat":
            return _care(doc, action, args)
        "plant", "harvest", "buy_seed", "buy_food":
            return _crop(doc, action, args, now)
        "breed":
            return _breed(doc, str(args.get("id", "")), str(args.get("mate", "")))
        "adopt", "activate", "reserve", "expand":
            return _capacity(doc, action, args)
    return _fail("Ação desconhecida")


static func _care(doc: Dictionary, action: String, args: Dictionary) -> Dictionary:
    var id: String = str(args.get("id", ""))
    var farm: Dictionary = doc["farm"]
    if not doc["pets"].has(id) or farm["animal_profiles"][id]["slot"] != "active":
        return _fail("Selecione um animal ativo")
    var pet: MaricaPet = PET.from_snapshot(doc["pets"][id])["pet"]
    var care: Dictionary = pet.to_snapshot()["careState"]
    var result: Dictionary
    match action:
        "feed":
            var kind: String = str(args.get("kind", ""))
            if not CATALOG.CROPS.has(kind) or farm["inventory"][kind] <= 0:
                return _fail("Sem alimento desse tipo")
            if float(care["hunger"]) <= 0.0:
                return _fail("O animal já está alimentado")
            farm["inventory"][kind] -= 1
            care["hunger"] = maxf(0.0, care["hunger"] - CATALOG.CROPS[kind]["quality"])
        "care":
            care["hygiene"] = 1.0
        "interact":
            care["affection"] = minf(1.0, care["affection"] + 0.2)
            pet = pet.gain_affection(0.03)["pet"]
        "rest":
            care["energy"] = 1.0
        "treat":
            var treated: Dictionary = pet.apply_treatment(str(args.get("kind", "basic")))
            if not treated.get("ok", false):
                return treated
            if farm["coins"] < treated["cost"]:
                return _fail("Coins insuficientes para o veterinário")
            farm["coins"] -= treated["cost"]
            pet = treated["pet"]
    result = pet.with_care_state(care)
    if not result.get("ok", false):
        return result
    doc["pets"][id] = result["pet"].to_snapshot()
    return _ok("Cuidado registrado")


static func _crop(doc: Dictionary, action: String, args: Dictionary, now: float) -> Dictionary:
    var farm: Dictionary = doc["farm"]
    var kind: String = str(args.get("kind", ""))
    var plot: String = str(args.get("plot", ""))
    if action in ["plant", "harvest"] and not _valid_plot(plot):
        return _fail("Canteiro inválido")
    if action == "harvest":
        if not farm["plots"].has(plot):
            return _fail("Canteiro vazio")
        var entry: Dictionary = farm["plots"][plot]
        kind = entry["kind"]
        if CATALOG.stage(kind, entry["planted_at"], now) != 3:
            return _fail("Ainda está crescendo")
        farm["inventory"][kind] += CATALOG.CROPS[kind]["yield"]
        farm["coins"] += CATALOG.CROPS[kind]["price"] * 2
        farm["reputation"] += 2
        if kind == "fruit":
            entry["planted_at"] = now
        else:
            farm["plots"].erase(plot)
        return _ok("Colheita guardada")
    if not CATALOG.CROPS.has(kind):
        return _fail("Cultivo inválido")
    if kind == "fruit" and farm["expansions"] == 0:
        return _fail("Árvore liberada após expansão")
    if action == "plant":
        if farm["plots"].has(plot) or farm["seeds"][kind] <= 0:
            return _fail("Canteiro ocupado ou sem semente")
        farm["seeds"][kind] -= 1
        farm["plots"][plot] = {"kind": kind, "planted_at": now}
        return _ok("Semente plantada")
    var price: int = CATALOG.CROPS[kind]["price"] * (2 if action == "buy_food" else 1)
    if farm["coins"] < price:
        return _fail("Coins insuficientes")
    farm["coins"] -= price
    var stock: String = "inventory" if action == "buy_food" else "seeds"
    farm[stock][kind] += 1
    return _ok("Compra registrada")


static func _valid_plot(plot: String) -> bool:
    return (
        plot.is_valid_int()
        and str(int(plot)) == plot
        and int(plot) >= 0
        and int(plot) < CATALOG.MAX_PLOTS
    )


static func _capacity(doc: Dictionary, action: String, args: Dictionary) -> Dictionary:
    var farm: Dictionary = doc["farm"]
    var cap: int = CATALOG.capacity(int(farm["expansions"]))
    if action == "expand":
        var level: int = farm["expansions"]
        var price: int = CATALOG.expansion_price(level)
        if level >= CATALOG.MAX_EXPANSIONS or farm["coins"] < price:
            return _fail("Expansão indisponível")
        if int(farm["reputation"]) < level * 10:
            return _fail("Reputação insuficiente")
        farm["coins"] -= price
        farm["expansions"] += 1
        return _ok("Capacidade ampliada")
    if action == "adopt":
        return _adopt(doc, str(args.get("kind", "")), cap)
    return _move(doc, action, str(args.get("id", "")), cap)


static func _adopt(doc: Dictionary, species: String, cap: int) -> Dictionary:
    var farm: Dictionary = doc["farm"]
    if not CATALOG.ANIMALS.has(species):
        return _fail("Animal indisponível")
    if FARM.count_slot(farm, "active") >= cap or farm["coins"] < CATALOG.ANIMALS[species]:
        return _fail("Sem vaga ou Coins insuficientes")
    var id: String = _allocate_id(doc)
    var pet: MaricaPet = _new_pet(id, false)["pet"]
    doc["pets"][id] = pet.to_snapshot()
    farm["animal_profiles"][id] = FARM.profile(
        species,
        "F" if int(farm["next_id"]) % 2 == 0 else "M",
        "active",
        float(doc["last_observed_at"])
    )
    farm["coins"] -= CATALOG.ANIMALS[species]
    return _ok("Animal adotado")


static func _breed(doc: Dictionary, first: String, second: String) -> Dictionary:
    var pair: Dictionary = BREEDING.validate_pair(doc, first, second)
    if not pair.get("ok", false):
        return pair
    var farm: Dictionary = doc["farm"]
    if FARM.count_slot(farm, "nursery") >= CATALOG.NURSERY_CAPACITY:
        return _fail("Berçário sem vagas para reprodução")
    var id: String = _allocate_id(doc)
    var mother: String = pair["mother"]
    var father: String = pair["father"]
    var child: Dictionary = BREEDING.create_child(doc, mother, father, id)
    if not child.get("ok", false):
        return child
    var now: float = doc["last_observed_at"]
    doc["pets"][id] = child["pet"].to_snapshot()
    farm["animal_profiles"][id] = FARM.profile(
        farm["animal_profiles"][mother]["species"],
        "F" if int(farm["next_id"]) % 2 == 0 else "M",
        "nursery",
        now
    )
    farm["breeding_events"][id] = {"mother": mother, "father": father, "at": now}
    return _ok("Filhote chegou ao berçário")


static func _move(doc: Dictionary, action: String, id: String, cap: int) -> Dictionary:
    var farm: Dictionary = doc["farm"]
    if not farm["animal_profiles"].has(id):
        return _fail("Animal desconhecido")
    var profile: Dictionary = farm["animal_profiles"][id]
    if profile["slot"] == "memorial":
        return _fail("Memória da linhagem")
    if action == "activate":
        if profile["slot"] == "active":
            return _ok()
        if FARM.count_slot(farm, "active") >= cap:
            return _fail("Sem vaga ativa")
        profile["slot"] = "active"
        return _ok("Animal ativado")
    if doc["pets"][id]["soulbound"]:
        return _fail("Fundador permanece na fazenda")
    profile["slot"] = "reserve"
    return _ok("Animal na reserva")


static func _ok(message: String = "") -> Dictionary:
    return {"ok": true, "message": message}


static func _fail(message: String) -> Dictionary:
    return {"ok": false, "error": message}
