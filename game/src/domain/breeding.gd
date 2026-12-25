class_name MaricaBreeding
extends RefCounted

# SPEC-001 FR-025–028. Candidate simple model: opposite-sex, adult, healthy,
# same species, no common ancestry within two generations, two-day cooldown.
const CATALOG = preload("res://src/domain/farm_catalog.gd")
const PET = preload("res://src/domain/pet.gd")


static func validate_pair(doc: Dictionary, first: String, second: String) -> Dictionary:
    var pets: Dictionary = doc["pets"]
    var profiles: Dictionary = doc["farm"]["animal_profiles"]
    if first == second or not pets.has(first) or not pets.has(second):
        return _fail("Selecione dois animais diferentes")
    var mother: String = first if profiles[first]["sex"] == "F" else second
    var father: String = second if mother == first else first
    if profiles[mother]["sex"] != "F" or profiles[father]["sex"] != "M":
        return _fail("Par precisa ter sexos diferentes")
    if profiles[mother]["species"] != profiles[father]["species"]:
        return _fail("Par precisa ter a mesma espécie")
    if (
        not _eligible(pets[mother], profiles[mother])
        or not _eligible(pets[father], profiles[father])
    ):
        return _fail("Animais adultos, ativos e saudáveis são necessários")
    if related(pets, mother, father):
        return _fail("Consanguinidade próxima: ancestral comum em até duas gerações")
    if _cooldown(doc, mother, father):
        return _fail("Aguarde dois dias entre reproduções")
    return {"ok": true, "mother": mother, "father": father}


static func related(pets: Dictionary, first: String, second: String) -> bool:
    var lhs: Dictionary = _ancestors(pets, first)
    var rhs: Dictionary = _ancestors(pets, second)
    for id in lhs:
        if rhs.has(id):
            return true
    return false


static func _ancestors(pets: Dictionary, id: String) -> Dictionary:
    var seen: Dictionary = {id: true}
    var queue: Array = [id]
    for depth in range(2):
        var next: Array = []
        for ancestor in queue:
            for parent in pets[ancestor]["pedigree"]["parentPetIds"]:
                if not seen.has(parent):
                    seen[parent] = true
                    next.append(parent)
        queue = next
    return seen


static func _eligible(pet: Dictionary, profile: Dictionary) -> bool:
    return (
        profile["slot"] == "active"
        and pet["lifecycle"]["stage"] == "adult"
        and pet["healthState"]["status"] == "healthy"
        and MaricaCare.quality(pet["careState"])["quality"] >= 0.5
    )


static func _cooldown(doc: Dictionary, mother: String, father: String) -> bool:
    for event in doc["farm"]["breeding_events"].values():
        if (
            mother in [event["mother"], event["father"]]
            or father in [event["mother"], event["father"]]
        ):
            if doc["last_observed_at"] - event["at"] < CATALOG.BREED_COOLDOWN:
                return true
    return false


static func create_child(doc: Dictionary, mother: String, father: String, id: String) -> Dictionary:
    var m: Dictionary = doc["pets"][mother]
    var f: Dictionary = doc["pets"][father]
    var family: Dictionary = m["pedigree"]
    var traits: Dictionary = {}
    for trait_name in m["geneticPotential"]:
        if not f["geneticPotential"].has(trait_name):
            return _fail("Incompatible parental traits")
        traits[trait_name] = (
            (float(m["geneticPotential"][trait_name]) + float(f["geneticPotential"][trait_name]))
            / 2.0
        )
    return PET.create_composite(
        id,
        {
            "lineageId": family["lineageId"],
            "founderPetId": family["founderPetId"],
            "generation": maxi(int(family["generation"]), int(f["pedigree"]["generation"])) + 1,
            "parentPetIds": [mother, father]
        },
        null,
        traits,
        null,
        null,
        false,
        0.0
    )


static func _fail(message: String) -> Dictionary:
    return {"ok": false, "error": message}
