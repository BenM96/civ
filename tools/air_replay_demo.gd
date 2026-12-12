extends SceneTree
## Plays a demo battle replay with aircraft (see BattleView's fly-past): our
## Bomber, two Fighters, two Infantry and an AT Infantry at a Pink colony
## extractor guarded by Stinger Infantry, a
## Tank, two Infantry and a Fighter. The fight is really fought (Combat),
## retried with new dice until some aircraft are shot down, someone breaks
## and the Bomber gets through to bomb; then the replay plays in a window.
## With `big`: a bigger fight over three tiles side by side - our Tank,
## Infantry and Assault Infantry next to the extractor, with a Bomber,
## Fighters, a Fighter Bomber and a Chopper over them, against their
## Infantry, Stinger Infantry, an Anti-Aircraft Gun, a Tank Destroyer and
## two Fighters.
##   Godot --path . -s tools/air_replay_demo.gd [-- big]            watch it
##   Godot --path . -s tools/air_replay_demo.gd -- [big] <dir>      save frames there

var game
var shots_dir := ""
var big := false
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg == "big":
			big = true
		else:
			shots_dir = arg
	var setup := GameSetup.default_setup()
	setup.world_seed = 4242
	setup.tutorial_tips = false
	Game.pending_setup = setup
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var map: HexMap = game.map
	var p: Player = game.local_player
	var r: Player = null
	for q in game.players:
		if q != p:
			r = q
			break
	game.turns.ais.clear()
	var enemy: Player = r
	var site := Vector2i(-999, -999)
	for h in map.tiles:
		var t := map.get_tile(h)
		if Hex.distance(h, enemy.hex) == 2 and t.is_passable() and t.structure == Structure.Type.NONE:
			site = h
			break
	map.set_terrain(site, Terrain.Type.FOUNDATION)
	map.set_structure(site, Structure.Type.EXTRACTOR, enemy.id, enemy.id)
	# The big fight's other two tiles: next to the extractor, free to stand on.
	var sides: Array[Vector2i] = []
	for n in Hex.neighbors(site):
		var t := map.get_tile(n)
		if t and t.is_passable() and t.structure == Structure.Type.NONE and map.get_player_at(n) == null \
				and sides.size() < 2:
			sides.append(n)
	var battle: Array = [[site.x, site.y]]
	if big:
		for n in sides:
			battle.append([n.x, n.y])
	for t in ResourceDeposit.Type.values():
		p.economy.add_resource(t, 100)
		enemy.economy.add_resource(t, 100)
	var chosen := -1
	var report := {}
	var bomber: Bomber = null
	for attempt in range(1, 200):
		var made: Array[Unit] = []
		var put := func(owner: Player, u: Unit, m: Mission, hp := -1, at := site) -> void:
			u.upkeep = 0
			owner.add_unit(u)
			u.hex = at
			u.mission = m
			m.unit = u
			u._set_state(Unit.State.ON_MISSION)
			if hp > 0:
				u.health = hp
			made.append(u)
		bomber = Bomber.new()
		if big:
			var a: Vector2i = sides[0]
			var b: Vector2i = sides[1]
			put.call(enemy, Infantry.new(), MoveMission.new(site), 4)
			put.call(enemy, StingerInfantry.new(), MoveMission.new(site))
			put.call(enemy, Infantry.new(), MoveMission.new(a), -1, a)
			put.call(enemy, TankDestroyer.new(), MoveMission.new(a), -1, a)
			put.call(enemy, AntiAircraftGun.new(), MoveMission.new(a), 5, a)
			put.call(enemy, Fighter.new(), SortieMission.new(site))
			put.call(enemy, Fighter.new(), SortieMission.new(a), 7, a)
			put.call(p, Tank.new(), MoveMission.new(b), -1, b)
			put.call(p, Infantry.new(), MoveMission.new(b), -1, b)
			put.call(p, Infantry.new(), MoveMission.new(b), 5, b)
			put.call(p, AssaultInfantry.new(), MoveMission.new(b), -1, b)
			put.call(p, bomber, CarpetBombMission.new(site))
			put.call(p, Fighter.new(), SortieMission.new(site))
			put.call(p, Fighter.new(), SortieMission.new(a), -1, a)
			put.call(p, FighterBomber.new(), SortieMission.new(a), -1, a)
			put.call(p, Chopper.new(), SortieMission.new(b), -1, b)
		else:
			put.call(enemy, StingerInfantry.new(), MoveMission.new(site))
			put.call(enemy, Tank.new(), MoveMission.new(site), 6)
			put.call(enemy, Infantry.new(), MoveMission.new(site), 3)
			put.call(enemy, Infantry.new(), MoveMission.new(site))
			put.call(enemy, Fighter.new(), SortieMission.new(site))
			put.call(p, bomber, CarpetBombMission.new(site))
			put.call(p, Fighter.new(), SortieMission.new(site))
			put.call(p, Fighter.new(), SortieMission.new(site), 6)
			put.call(p, Infantry.new(), MoveMission.new(site))
			put.call(p, Infantry.new(), MoveMission.new(site))
			put.call(p, AtInfantry.new(), MoveMission.new(site))
		map.strikes.clear()
		var reps := Combat.resolve(map, [battle], attempt)
		report = reps[0]
		var died := 0
		var broke := 0
		for e: Dictionary in report["events"]:
			if e["result"] == "dead":
				died += 1
			elif e["result"] == "broken":
				broke += 1
		if died >= 2 and broke >= 1 and bomber.health > 0 and bomber.state == Unit.State.ON_MISSION:
			chosen = attempt
			print("attempt ", attempt, ": ", report["events"].size(), " shots, ", died, " died, ", broke, " broke")
			break
		for u in made:
			if u in u.player.units:
				u.player.remove_unit(u)
	if chosen < 0:
		print("no good outcome")
		quit()
		return
	bomber.mission.air_return()
	var all: Array = [report]
	all.append_array(StructureStrikes.reports(map))
	var merged: Array = game.merge_bombing(game.group_by_place(all))
	print("replays: ", merged.size(), " bombing merged: ", merged[0].has("bombing"))
	if merged[0].has("bombing"):
		print(merged[0]["bombing"]["message"])
	print(report["message"])
	if shots_dir == "":
		await game.camera.glide_to(map.hex_to_world(site))
		await create_timer(Game.BATTLE_LOOK_TIME).timeout
		await game.hud.play_battle(merged[0], map, [], {}, true)
		quit()
		return
	game.hud.play_battle(merged[0], map)
	for k in 90:
		await create_timer(0.25).timeout
		root.get_viewport().get_texture().get_image().save_png("%s/air_%02d.png" % [shots_dir, k])
	quit()
