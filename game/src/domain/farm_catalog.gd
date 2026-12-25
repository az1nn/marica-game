class_name MaricaFarmCatalog
extends RefCounted

# SPEC-004 G460–G485. Initial roster is fixed; prices/timing are candidate balance.
const ANIMALS: Dictionary = {"dog": 45, "capybara": 65, "chicken": 25}
const CROPS: Dictionary = {
    "corn": {"seconds": 21600, "quality": 0.45, "price": 3, "yield": 3},
    "tomato": {"seconds": 14400, "quality": 0.35, "price": 3, "yield": 2},
    "carrot": {"seconds": 10800, "quality": 0.55, "price": 2, "yield": 2},
    "fruit": {"seconds": 43200, "quality": 0.65, "price": 12, "yield": 4},
}
const INITIAL_CROPS: Array[String] = ["corn", "tomato", "carrot"]
const MAX_PLOTS: int = 9
const NURSERY_CAPACITY: int = 4
const MAX_EXPANSIONS: int = 3
const LIFE_SECONDS: float = 21.0 * 86400.0
const MIN_LIFE_SECONDS: float = 14.0 * 86400.0
const MAX_LIFE_SECONDS: float = 28.0 * 86400.0
const BREED_COOLDOWN: float = 2.0 * 86400.0


static func stage(kind: String, planted_at: float, now: float) -> int:
    if not CROPS.has(kind):
        return -1
    var fraction: float = clampf((now - planted_at) / float(CROPS[kind]["seconds"]), 0, 1)
    return mini(3, int(floor(fraction * 3.0)))


static func capacity(expansions: int) -> int:
    return 4 + 2 * expansions


static func level(reputation: int) -> int:
    return 1 + int(reputation / 10.0)


static func expansion_price(expansions: int) -> int:
    return 35 + 25 * expansions
