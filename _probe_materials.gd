extends SceneTree
## Dev probe: inspect how the kit GLB materials imported into Godot.
##   godot --headless --path <project> --script _probe_materials.gd
## (Run from the project dir so res:// resolves.)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for glb in [
		"res://assets/stonewarren_kit/sw_lamp_post.glb",
		"res://assets/stonewarren_kit/sw_warren_hut.glb",
	]:
		print("=== " + glb + " ===")
		var ps: PackedScene = load(glb)
		var inst := ps.instantiate()
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				for i in mi.get_surface_override_material_count():
					var m := mi.get_active_material(i)
					if m != null:
						var em: Variant = m.get("emission_enabled") if m.get("emission_enabled") != null else "?"
						var ee: Variant = m.get("emission_energy_multiplier") if m.get("emission_energy_multiplier") != null else "?"
						var alb: Variant = m.get("albedo_color") if m.get("albedo_color") != null else "?"
						var tr: Variant = m.get("transparency") if m.get("transparency") != null else "?"
						print("  node=%s mat=%s emission=%s energy=%s albedo=%s transp=%s" % [
							mi.name, m.resource_name, em, ee, alb, tr])
			for c in n.get_children():
				stack.append(c)
		inst.free()
	quit()
