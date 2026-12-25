class_name MaricaFarmState
extends RefCounted

# Farm-specific persisted data, independent of Node, wall clock and concrete storage.
const CATALOG = preload("res://src/domain/farm_catalog.gd")
const MAX_SAFE: float = 9007199254740991.0
const SLOTS: Array[String] = ["active", "nursery", "reserve", "memorial"]


static func initial() -> Dictionary:
    return {
        "animal_profiles": {},
        "breeding_events": {},
        "plots": {},
        "inventory": {"corn": 2, "tomato": 2, "carrot": 2, "fruit": 0},
        "seeds": {"corn": 2, "tomato": 2, "carrot": 2, "fruit": 0},
        "coins": 80,
        "reputation": 0,
        "expansions": 0,
        "next_id": 1,
    }


static func profile(
    species: String, sex: String, slot: String, born_at: float, age: float = 0.0
) -> Dictionary:
    return {
        "species": species,
        "sex": sex,
        "slot": slot,
        "born_at": born_at,
        "age_seconds": age,
        "pending_seconds": 0.0,
        "life_seconds": CATALOG.LIFE_SECONDS
    }


static func count_slot(farm: Dictionary, slot: String) -> int:
    var found: int = 0
    for item in farm["animal_profiles"].values():
        if item["slot"] == slot:
            found += 1
    return found


static func validate(farm: Variant, pets: Dictionary) -> bool:
    if not _fields(farm, initial().keys()):
        return false
    if not _integer(farm["expansions"], CATALOG.MAX_EXPANSIONS):
        return false
    if not _integer(farm["coins"]) or not _integer(farm["reputation"]):
        return false
    if not _integer(farm["next_id"]) or int(farm["next_id"]) < 1:
        return false
    if not _validate_profiles(farm, pets):
        return false
    return _validate_plots(farm) and _validate_stock(farm) and _validate_breeding(farm, pets)


static func _validate_profiles(farm: Dictionary, pets: Dictionary) -> bool:
    var profiles: Variant = farm["animal_profiles"]
    if typeof(profiles) != TYPE_DICTIONARY or profiles.size() != pets.size():
        return false
    for pet_id in pets:
        if not profiles.has(pet_id):
            return false
        var item: Variant = profiles[pet_id]
        if not _fields(
            item,
            ["species", "sex", "slot", "born_at", "age_seconds", "pending_seconds", "life_seconds"]
        ):
            return false
        if not CATALOG.ANIMALS.has(item["species"]) or item["sex"] not in ["F", "M"]:
            return false
        if item["slot"] not in SLOTS or not _number(item["age_seconds"]):
            return false
        if not _valid_clock(item):
            return false
        if not _valid_slot(item, pets[pet_id]):
            return false
    return (
        count_slot(farm, "active") <= CATALOG.capacity(int(farm["expansions"]))
        and count_slot(farm, "nursery") <= CATALOG.NURSERY_CAPACITY
    )


static func _valid_clock(item: Dictionary) -> bool:
    return (
        _number(item["born_at"])
        and _number(item["life_seconds"])
        and item["life_seconds"] >= CATALOG.MIN_LIFE_SECONDS
        and item["life_seconds"] <= CATALOG.MAX_LIFE_SECONDS
        and float(item["age_seconds"]) <= float(item["life_seconds"])
        and _number(item["pending_seconds"])
        and item["pending_seconds"] < 3600.0
    )


static func _valid_slot(item: Dictionary, pet: Dictionary) -> bool:
    return (
        (item["slot"] == "memorial") == (pet["lifecycle"]["status"] == "ended")
        and (not pet["soulbound"] or item["species"] == "dog")
    )


static func _validate_breeding(farm: Dictionary, pets: Dictionary) -> bool:
    var events: Variant = farm["breeding_events"]
    if typeof(events) != TYPE_DICTIONARY:
        return false
    for id in events:
        if not _valid_breeding_event(id, events[id], farm["animal_profiles"], pets):
            return false
    for id in pets:
        var parents: Array = pets[id]["pedigree"]["parentPetIds"]
        if (parents.size() == 2) != events.has(id):
            return false
    return true


static func _valid_breeding_event(
    id: Variant, event: Variant, profiles: Dictionary, pets: Dictionary
) -> bool:
    if not pets.has(id) or not _fields(event, ["mother", "father", "at"]):
        return false
    var mother: Variant = event["mother"]
    var father: Variant = event["father"]
    if not pets.has(mother) or not pets.has(father) or mother == father:
        return false
    if not _number(event["at"]) or profiles[id]["born_at"] != event["at"]:
        return false
    if profiles[mother]["sex"] != "F" or profiles[father]["sex"] != "M":
        return false
    return (
        profiles[id]["species"] == profiles[mother]["species"]
        and profiles[id]["species"] == profiles[father]["species"]
        and pets[id]["pedigree"]["parentPetIds"] == [mother, father]
        and pets[id]["pedigree"]["generation"] > pets[mother]["pedigree"]["generation"]
        and pets[id]["pedigree"]["generation"] > pets[father]["pedigree"]["generation"]
        and not pets[id]["soulbound"]
        and not MaricaBreeding.related(pets, mother, father)
    )


static func _validate_plots(farm: Dictionary) -> bool:
    var plots: Variant = farm["plots"]
    if typeof(plots) != TYPE_DICTIONARY or plots.size() > CATALOG.MAX_PLOTS:
        return false
    for key in plots:
        if typeof(key) != TYPE_STRING or not key.is_valid_int():
            return false
        if str(int(key)) != key or int(key) < 0 or int(key) >= CATALOG.MAX_PLOTS:
            return false
        var plot: Variant = plots[key]
        if not _fields(plot, ["kind", "planted_at"]):
            return false
        if not CATALOG.CROPS.has(plot["kind"]) or not _number(plot["planted_at"]):
            return false
        if plot["kind"] == "fruit" and int(farm["expansions"]) == 0:
            return false
    return true


static func _validate_stock(farm: Dictionary) -> bool:
    for name in ["inventory", "seeds"]:
        var stock: Variant = farm[name]
        if not _fields(stock, CATALOG.CROPS.keys()):
            return false
        for count in stock.values():
            if not _integer(count):
                return false
    return true


static func _fields(value: Variant, keys: Array) -> bool:
    if typeof(value) != TYPE_DICTIONARY or value.size() != keys.size():
        return false
    for key in keys:
        if not value.has(key):
            return false
    return true


static func _number(value: Variant) -> bool:
    return (
        typeof(value) in [TYPE_INT, TYPE_FLOAT]
        and is_finite(float(value))
        and float(value) >= 0.0
        and float(value) <= MAX_SAFE
    )


static func _integer(value: Variant, maximum: float = MAX_SAFE) -> bool:
    return _number(value) and floorf(float(value)) == float(value) and float(value) <= maximum
