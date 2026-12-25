class_name MaricaLeaderboardPort
extends RefCounted

# G492/G497. Core gameplay never depends on an online service.
# No client-submitted score is accepted or represented as an official ranking.


func submit(_proof: Dictionary) -> Dictionary:
    return {"ok": false, "status": "offline", "message": "Ranking indisponível offline"}


func rankings() -> Dictionary:
    return {"ok": false, "status": "offline", "entries": []}
