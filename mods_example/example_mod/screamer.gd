extends RefCounted
## Example behavior hook for the Screamer (mods_example/example_mod).
## The game calls these methods if they exist. Only the host runs them.
##   setup(z)            once, when the zombie spawns
##   tick(z, delta)      every physics frame; return true to skip the built-in AI this frame
##   on_hit(z, amount)   when it takes damage
##   on_death(z)         when it dies
## `z` is the Zombie node: z.def (enemy JSON), z.bp (behavior JSON), z.hp, z.state,
## z.target, z.alert_to(pos), z.global_position, z.velocity.

var cooldown := 0.0


func setup(z) -> void:
	cooldown = 0.0


func tick(z, delta: float) -> bool:
	cooldown = maxf(0.0, cooldown - delta)
	return false  # keep the built-in shamble AI


func on_hit(z, amount: float) -> void:
	if cooldown > 0.0:
		return
	cooldown = 6.0
	z.get_node("/root/Audio").sfx_at("groan3", z.global_position, 6.0)
	var r := float(z.bp.get("scream_radius", 22.0))
	for other in z.get_tree().get_nodes_in_group("zombies"):
		if other != z and other.global_position.distance_to(z.global_position) < r:
			other.alert_to(z.global_position)


func on_death(z) -> void:
	z.get_node("/root/Audio").sfx_at("groan1", z.global_position, 3.0)
