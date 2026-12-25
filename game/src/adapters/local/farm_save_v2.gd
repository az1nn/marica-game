class_name MaricaFarmSaveV2
extends RefCounted

# V2 extends the established V1 pet envelope; strict V1 reader and fixtures stay intact.
const V1 = preload("res://src/adapters/local/save_v1_validator.gd")
const FARM = preload("res://src/domain/farm_state.gd")
const CATALOG = preload("res://src/domain/farm_catalog.gd")


static func validate(snapshot: Variant) -> Dictionary:
    if typeof(snapshot) != TYPE_DICTIONARY or snapshot.get("schema_version") != 2:
        return {"ok": false, "error": "Unsupported farm schema"}
    if snapshot.size() != 6 or not snapshot.has("farm"):
        return {"ok": false, "error": "Invalid farm envelope"}
    var legacy: Dictionary = snapshot.duplicate(true)
    legacy.erase("farm")
    legacy["schema_version"] = 1
    if not _project_reproduction(legacy, snapshot["farm"]):
        return {"ok": false, "error": "Invalid reproductive ancestry"}
    var checked: Dictionary = V1.validate(legacy)
    if not checked.get("ok", false):
        return checked
    if not FARM.validate(snapshot["farm"], snapshot["pets"]):
        return {"ok": false, "error": "Invalid farm state"}
    for profile in snapshot["farm"]["animal_profiles"].values():
        if float(profile["born_at"]) > float(snapshot["last_observed_at"]):
            return {"ok": false, "error": "Animal timestamp after logical clock"}
    for plot in snapshot["farm"]["plots"].values():
        if float(plot["planted_at"]) > float(snapshot["last_observed_at"]):
            return {"ok": false, "error": "Crop timestamp after logical clock"}
    return {"ok": true, "document": snapshot.duplicate(true)}


# V1 accepts only same-lineage ancestry. V2 retains both parent IDs, verifies
# maternal lineage and cross-lineage paternal ancestry, then projects only the
# maternal parent into a detached V1 envelope for its pre-existing checks.
static func _project_reproduction(legacy: Dictionary, farm: Variant) -> bool:
    if typeof(farm) != TYPE_DICTIONARY:
        return false
    if typeof(legacy.get("pets")) != TYPE_DICTIONARY:
        return false
    if typeof(legacy.get("succession_events")) != TYPE_DICTIONARY:
        return false
    var pets: Dictionary = legacy["pets"]
    for id in pets:
        if typeof(pets[id]) != TYPE_DICTIONARY:
            return false
        var pedigree: Variant = pets[id].get("pedigree")
        if typeof(pedigree) != TYPE_DICTIONARY:
            return false
        var parents: Variant = pedigree.get("parentPetIds")
        if typeof(parents) != TYPE_ARRAY:
            return false
        if parents.size() == 2:
            if not _project_pair(legacy, id, parents):
                return false
    return true


static func _project_pair(legacy: Dictionary, id: String, parents: Array) -> bool:
    var pets: Dictionary = legacy["pets"]
    var events: Dictionary = legacy["succession_events"]
    if not pets.has(parents[0]) or not pets.has(parents[1]) or parents[0] == parents[1]:
        return false
    # Validate frozen parent equality against the unprojected record first.
    if events.has(id):
        if typeof(events[id]) != TYPE_DICTIONARY:
            return false
        if events[id].get("parent_snapshot") != pets[id]:
            return false
        events[id]["parent_snapshot"]["pedigree"]["parentPetIds"] = [parents[0]]
    pets[id]["pedigree"]["parentPetIds"] = [parents[0]]
    return true


static func migrate_v1(source: Variant) -> Dictionary:
    var checked: Dictionary = V1.validate(source)
    if not checked.get("ok", false):
        return checked
    var document: Dictionary = checked["document"]
    document["schema_version"] = 2
    document["revision"] = 0  # New file; the old V1 revision and bytes remain untouched.
    var farm: Dictionary = FARM.initial()
    var keys: Array = document["pets"].keys()
    keys.sort()
    for key in keys:
        var pet: Dictionary = document["pets"][key]
        var life: Dictionary = pet["lifecycle"]
        var slot: String = "memorial"
        if life["status"] == "active":
            if FARM.count_slot(farm, "active") < CATALOG.capacity(0):
                slot = "active"
            elif FARM.count_slot(farm, "nursery") < CATALOG.NURSERY_CAPACITY:
                slot = "nursery"
            else:
                slot = "reserve"
        var age: float = 0.0
        if life["stage"] == "adult":
            age = CATALOG.LIFE_SECONDS / 3.0
        elif life["stage"] == "senior":
            age = CATALOG.LIFE_SECONDS * 2.0 / 3.0
        # V1 contains dog lineage only; no invented historical dates or identity changes.
        farm["animal_profiles"][key] = FARM.profile(
            "dog",
            "F" if hash(key) % 2 == 0 else "M",
            slot,
            maxf(0.0, document["last_observed_at"] - age),
            age
        )
    document["farm"] = farm
    return validate(document)
