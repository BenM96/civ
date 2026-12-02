class_name FlightCrewTip
extends Tutorial
## The tech that unlocks Flight Crew Quarters has been researched.


func _init() -> void:
	super("flight_crew_quarters", "Flight Crew Quarters", Tutorials.TECH_RESEARCHED,
		"You can now build Flight Crew Quarters (up to 3, with a Hangar). Each one makes your " +
		"aircraft refit 1 turn faster after every flight, so they are back in the air sooner.")
	unlocks = FlightCrewQuarters.ID
