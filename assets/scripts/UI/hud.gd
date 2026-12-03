extends Control

@export var health_component : HealthComponent
@export var weapon_controller : WeaponController

func _process(delta: float) -> void:
	var weapon_data = Managers.weapon_manager.weapons[Managers.weapon_manager.current_slot]
	%HealthLabel.text = str(int(health_component.current_health))
	
	if not weapon_controller.current_weapon:
		%AmmoBox.visible = false
	else:
		%AmmoBox.visible = true
		%AmmoLabel.text = str(weapon_data.ammo) + "/" + str(weapon_controller.current_weapon.max_ammo)
