class_name Registry
extends RefCounted
## Every list of game content in one place: when you add a unit, building,
## room, structure, resource, mission or tutorial tip, write its file and add its script
## here. Each list is in the order the game shows or uses it (see the
## functions that read them: Player._init(), Building.create_all(),
## Room.create_all(), Buildable.create_all(), ResourceDeposit, MissionRegistry).
##
## Techs are the exception: they're found by scanning scripts/techs/tier_N/
## (see TechList), because the folder a tech is in is its tier.


## Units a hub can train (each a Unit script), in the Training panel's
## order. Battle Group stars and Guards aren't trained, so aren't listed.
static func units() -> Array[GDScript]:
	return [Miner, Builder,
		Infantry, AssaultInfantry, AtInfantry, StingerInfantry,
		Apc, TankDestroyer, Tank, AntiAircraftGun,
		Chopper, Fighter, FighterBomber, Bomber]


## Hub buildings, in the Buildings panel's order.
static func buildings() -> Array[GDScript]:
	return [Greenhouse, BarracksBuilding, GarageBuilding, HangarBuilding, MedBayBuilding,
		RegenLab, SurgicalWard, MachineShop, RepairBay, FlightCrewQuarters]


## The hub's rooms, in the Central Hub panel's order.
static func rooms() -> Array[GDScript]:
	return [MissionBriefingRoom, AirlockRoom, MedBayRoom, QrfRoom, GuardRoom, BreakRoom, BarracksRoom,
		HangarRoom, GarageRoom]


## What Builders can build, in their menu's order (those with a
## Structure.Type stand on a tile as a structure).
static func buildables() -> Array[GDScript]:
	return [FoundationBuildable, BridgeBuildable, ExtractorBuildable, ConveyorBuildable,
		CommandPointBuildable, FobBuildable, SupplyDepotBuildable, ClearRubbleBuildable]


## Resources (each a ResourceType script). Deposits are placed in this
## order, one per tile at most - Gold first, as it's rare and small, so
## commoner resources don't crowd it out.
static func resources() -> Array[GDScript]:
	return [GoldResource, TitaniumResource, SedimentResource, BiomassResource, ElectrumResource]


## Every mission, in the order Mission Briefing lists them. (A Battle Group
## unit's own mission is never offered - no unit lists it as allowed.)
static func missions() -> Array[GDScript]:
	return [MoveMission, PatrolMission, GuardMission, EscortMission, SortieMission, InterceptMission, CarpetBombMission,
		QrfMission, RegroupMission, RebaseMission, HealAtHubMission, CaptureMission, HarvestMission, ResearchMission, BuildMission,
		RepairMission, MedicMission, MechanicMission, DemolishMission, SiegeMission, BattleGroupMission]


## Every tutorial tip (see Tutorials). When several are triggered at once
## they show in this order.
static func tutorials() -> Array[GDScript]:
	return [
		# The opening, one after another.
		WelcomeTip, TrainBuilderTip, BuilderTip, ResearchTip, GoldTip,
		# Unit types, as each is first trained.
		InfantryTip, ArmourTip, AirTip, BattleGroupsTip,
		# Specialist units, as each is unlocked.
		AssaultInfantryTip, AtInfantryTip, StingerInfantryTip,
		TankTip, TankDestroyerTip, AaGunTip,
		FighterTip, FighterBomberTip, BomberTip,
		# Structures, buildings and missions, as each is unlocked.
		SupplyDepotTip, CommandPointTip, FobTip, LabworkTip, MedicTip,
		BarracksTip, GarageTip, HangarTip, MedBayTip, RapidRecoveryTip, FlightCrewTip,
		# Events.
		FoodTip, EnemySightedTip, BattleTip, SiegeTip, HubDamagedTip, GuardLostTip, HowToWinTip,
		# HUD panels, the first time each is opened.
		HubPanelTip, BriefingPanelTip, GroupsPanelTip, FieldPanelTip, AirPanelTip,
		TrainingPanelTip, BuildingsPanelTip, ResearchPanelTip, FobPanelTip]
