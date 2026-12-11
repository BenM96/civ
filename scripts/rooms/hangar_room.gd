class_name HangarRoom
extends QuartersRoom
## Where aircraft live, and are held while training. Opened by the Hangar
## building. Aircraft never go to Mission Briefing: they wait here on
## Intercept or Standby and get their orders in Air Command (see
## AirCommandPanel). Back from any flight they refit here for
## AirUnit.REFIT_TURNS (one less per Flight Crew Quarters, two more per HP
## it came back missing - see
## Player.get_refit_turns()), which repairs them fully (see QuartersRoom),
## then go back on their duty.

const ID := "hangar"


func _init() -> void:
	super(ID, "Hangar", Unit.UnitType.AIR, HangarBuilding.ID)
	description += "\nAircraft live here and get their orders in Air Command (C): on Intercept they stand by to go after enemy aircraft; on Standby they wait for a Sortie."
	description += "\nBack from a flight they refit here for %d turns (each Flight Crew Quarters cuts a turn off), which also repairs them fully, then go back on Intercept or Standby." % AirUnit.REFIT_TURNS
