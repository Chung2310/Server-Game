extends RefCounted

const DEFENSE_SCALE := 100.0
const MIN_RESISTANCE := 0.2
const MAX_RESISTANCE := 2.0


static func calculate(
	base_damage: float,
	element: String,
	target: Node,
	source_power: float = 1.0,
	attack_multiplier: float = 1.0,
	crit_chance: float = 0.0,
	crit_multiplier: float = 1.5
) -> Dictionary:
	if base_damage <= 0.0 or not is_instance_valid(target):
		return {"amount": 0.0, "critical": false, "defense_multiplier": 1.0, "resistance_multiplier": 1.0}

	var target_defense := maxf(float(target.get("defense")), 0.0)
	var defense_multiplier := DEFENSE_SCALE / (DEFENSE_SCALE + target_defense)
	var resistance_multiplier := _resistance_multiplier(target, element)
	var amount := base_damage * maxf(source_power, 0.0) * maxf(attack_multiplier, 0.0)
	amount *= defense_multiplier * resistance_multiplier
	if amount <= 0.0:
		return {"amount": 0.0, "critical": false, "defense_multiplier": defense_multiplier, "resistance_multiplier": resistance_multiplier}
	var critical := randf() < clampf(crit_chance, 0.0, 0.75)
	if critical:
		amount *= maxf(1.0, crit_multiplier)
	amount = maxf(1.0, snappedf(amount, 0.1))
	return {
		"amount": amount,
		"critical": critical,
		"defense_multiplier": defense_multiplier,
		"resistance_multiplier": resistance_multiplier,
	}


static func _resistance_multiplier(target: Node, element: String) -> float:
	var resistances_value: Variant = target.get("element_resistances")
	if not resistances_value is Dictionary:
		return 1.0
	var resistances: Dictionary = resistances_value
	var elements := element.split("+", false)
	if elements.is_empty():
		return 1.0
	var product := 1.0
	for part in elements:
		product *= clampf(float(resistances.get(part, 1.0)), MIN_RESISTANCE, MAX_RESISTANCE)
	return pow(product, 1.0 / float(elements.size()))


static func color_for(element: String) -> Color:
	if element.contains("fire"):
		return Color(1.0, 0.43, 0.16)
	if element.contains("ice"):
		return Color(0.55, 0.88, 1.0)
	if element.contains("lightning"):
		return Color(0.82, 0.64, 1.0)
	if element.contains("wind"):
		return Color(0.4, 0.88, 1.0)
	return Color(1.0, 0.91, 0.72)
