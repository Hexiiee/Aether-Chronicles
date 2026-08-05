extends Resource
class_name ElementMatrix

# 10x10 interaction matrix
# matrix[attacker][defender] = damage multiplier
# Symmetric: matrix[A][B] = 1 / matrix[B][A]
# Values: 0.8 (disadvantage), 1.0 (neutral), 1.25 (advantage)

static var matrix: Dictionary = {
	ElementData.Element.PYRE: {
		ElementData.Element.AQUA: 0.8,
		ElementData.Element.TERRA: 1.25,
		ElementData.Element.VENTUS: 1.0,
		ElementData.Element.FULMEN: 1.0,
		ElementData.Element.LUX: 1.0,
		ElementData.Element.UMBRA: 1.25,
		ElementData.Element.GLACIES: 1.0,
		ElementData.Element.SONA: 1.0,
		ElementData.Element.AETHER: 0.8
	},
	ElementData.Element.AQUA: {
		ElementData.Element.PYRE: 1.25,
		ElementData.Element.TERRA: 0.8,
		ElementData.Element.VENTUS: 1.0,
		ElementData.Element.FULMEN: 1.0,
		ElementData.Element.LUX: 1.0,
		ElementData.Element.UMBRA: 1.0,
		ElementData.Element.GLACIES: 1.25,
		ElementData.Element.SONA: 0.8,
		ElementData.Element.AETHER: 1.0
	},
	ElementData.Element.TERRA: {
		ElementData.Element.PYRE: 0.8,
		ElementData.Element.AQUA: 1.25,
		ElementData.Element.VENTUS: 1.0,
		ElementData.Element.FULMEN: 1.0,
		ElementData.Element.LUX: 1.0,
		ElementData.Element.UMBRA: 0.8,
		ElementData.Element.GLACIES: 1.0,
		ElementData.Element.SONA: 1.0,
		ElementData.Element.AETHER: 1.25
	},
	ElementData.Element.VENTUS: {
		ElementData.Element.PYRE: 1.0,
		ElementData.Element.AQUA: 1.0,
		ElementData.Element.TERRA: 1.0,
		ElementData.Element.FULMEN: 0.8,
		ElementData.Element.LUX: 0.8,
		ElementData.Element.UMBRA: 1.0,
		ElementData.Element.GLACIES: 1.0,
		ElementData.Element.SONA: 1.25,
		ElementData.Element.AETHER: 1.25
	},
	ElementData.Element.FULMEN: {
		ElementData.Element.PYRE: 1.0,
		ElementData.Element.AQUA: 1.0,
		ElementData.Element.TERRA: 1.0,
		ElementData.Element.VENTUS: 1.25,
		ElementData.Element.LUX: 0.8,
		ElementData.Element.UMBRA: 1.25,
		ElementData.Element.GLACIES: 0.8,
		ElementData.Element.SONA: 1.0,
		ElementData.Element.AETHER: 1.0
	},
	ElementData.Element.LUX: {
		ElementData.Element.PYRE: 1.0,
		ElementData.Element.AQUA: 1.0,
		ElementData.Element.TERRA: 1.0,
		ElementData.Element.VENTUS: 1.25,
		ElementData.Element.FULMEN: 1.25,
		ElementData.Element.UMBRA: 1.0,
		ElementData.Element.GLACIES: 0.8,
		ElementData.Element.SONA: 0.8,
		ElementData.Element.AETHER: 1.0
	},
	ElementData.Element.UMBRA: {
		ElementData.Element.PYRE: 0.8,
		ElementData.Element.AQUA: 1.0,
		ElementData.Element.TERRA: 1.25,
		ElementData.Element.VENTUS: 1.0,
		ElementData.Element.FULMEN: 0.8,
		ElementData.Element.LUX: 1.0,
		ElementData.Element.GLACIES: 1.0,
		ElementData.Element.SONA: 1.25,
		ElementData.Element.AETHER: 1.0
	},
	ElementData.Element.GLACIES: {
		ElementData.Element.PYRE: 1.0,
		ElementData.Element.AQUA: 0.8,
		ElementData.Element.TERRA: 1.0,
		ElementData.Element.VENTUS: 1.0,
		ElementData.Element.FULMEN: 1.25,
		ElementData.Element.LUX: 1.25,
		ElementData.Element.UMBRA: 1.0,
		ElementData.Element.SONA: 1.0,
		ElementData.Element.AETHER: 0.8
	},
	ElementData.Element.SONA: {
		ElementData.Element.PYRE: 1.0,
		ElementData.Element.AQUA: 1.25,
		ElementData.Element.TERRA: 1.0,
		ElementData.Element.VENTUS: 0.8,
		ElementData.Element.FULMEN: 1.0,
		ElementData.Element.LUX: 1.25,
		ElementData.Element.UMBRA: 0.8,
		ElementData.Element.GLACIES: 1.0,
		ElementData.Element.AETHER: 1.0
	},
	ElementData.Element.AETHER: {
		ElementData.Element.PYRE: 1.25,
		ElementData.Element.AQUA: 1.0,
		ElementData.Element.TERRA: 0.8,
		ElementData.Element.VENTUS: 0.8,
		ElementData.Element.FULMEN: 1.0,
		ElementData.Element.LUX: 1.0,
		ElementData.Element.UMBRA: 1.0,
		ElementData.Element.GLACIES: 1.25,
		ElementData.Element.SONA: 1.0
	}
}

static func get_multiplier(attacker: ElementData.Element, defender: ElementData.Element) -> float:
	if attacker == defender:
		return 1.0
	var row = matrix.get(attacker, {})
	if row.is_empty():
		return 1.0
	return row.get(defender, 1.0)

static func validate_symmetry() -> bool:
	for attacker in ElementData.get_all():
		for defender in ElementData.get_all():
			if attacker == defender:
				continue
			var forward = get_multiplier(attacker, defender)
			var backward = get_multiplier(defender, attacker)
			if abs(forward * backward - 1.0) > 0.001:
				push_warning("Matrix asymmetry: %s vs %s = %f * %f = %f" % [
					ElementData.get_element_name(attacker),
					ElementData.get_element_name(defender),
					forward, backward, forward * backward
				])
				return false
	return true

static func validate_advantages() -> bool:
	for element in ElementData.get_all():
		var advantages = 0
		var disadvantages = 0
		for other in ElementData.get_all():
			if other == element:
				continue
			var val = get_multiplier(element, other)
			if val > 1.05:
				advantages += 1
			elif val < 0.95:
				disadvantages += 1
		if advantages != 2 or disadvantages != 2:
			push_warning("%s has %d advantages and %d disadvantages" % [ElementData.get_element_name(element), advantages, disadvantages])
			return false
	return true