class_name LitterView
extends Node3D
## Shows the loose things on the ground of a yard (see YardLitter): junk,
## stones, nuts and bolts, grass. They are pictures drawn by a path tracer
## from the direction of the game's camera, and bring their shadows along.


func setup(map: SimMapData) -> void:
	var path := "res://maps/%s_litter.res" % map.map_name
	if not ResourceLoader.exists(path):
		return
	var litter: YardLitter = load(path)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/litter.gdshader")
	mat.set_shader_parameter(&"pieces_tex", Pictures.take("ground/pieces"))
	mat.set_shader_parameter(&"light_tex", Pictures.take("ground/pieces_light"))
	mat.set_shader_parameter(&"play_half", map.play_half)
	mat.set_shader_parameter(&"play_round", map.round_edge())
	# Before the marks on the ground and everything else one can see through.
	mat.render_priority = -10
	for mesh in litter.meshes:
		var square := MeshInstance3D.new()
		square.mesh = mesh
		square.material_override = mat
		square.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(square)
