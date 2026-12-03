extends RefCounted
## Générateur de noms : chaque peuple a ses propres syllabes,
## ce qui donne une « couleur » sonore distincte à chaque culture.

const PEUPLES := [
	{"syl": ["ka", "ra", "to", "mi", "sa", "ren", "dur", "ul", "ba", "ko", "ta", "vo"], "fin": ["k", "n", "r", "an", "ok", "um", ""]},
	{"syl": ["e", "li", "an", "se", "lo", "ri", "va", "ne", "il", "ma", "thi", "sa"], "fin": ["el", "ia", "en", "is", "a", ""]},
	{"syl": ["ha", "zu", "ga", "ri", "mo", "ta", "ib", "na", "ka", "dje", "ur", "si"], "fin": ["ad", "ar", "im", "u", "ek", ""]},
	{"syl": ["bro", "ve", "ald", "ri", "ga", "thor", "un", "ei", "fa", "mo", "dra", "sk"], "fin": ["ld", "rn", "ik", "a", "ur", ""]},
]


static func nom(rng: RandomNumberGenerator, peuple: int, min_syl := 2, max_syl := 3) -> String:
	var p: Dictionary = PEUPLES[peuple % PEUPLES.size()]
	var syl: Array = p["syl"]
	var fin: Array = p["fin"]
	var n := rng.randi_range(min_syl, max_syl)
	var s := ""
	for i in n:
		s += str(syl[rng.randi() % syl.size()])
	s += str(fin[rng.randi() % fin.size()])
	return s.substr(0, 1).to_upper() + s.substr(1)
