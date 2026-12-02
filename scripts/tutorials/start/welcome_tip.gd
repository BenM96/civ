class_name WelcomeTip
extends Tutorial
## The first tip of a new game.


func _init() -> void:
	super("welcome", "Welcome to Extracting Mars", Tutorials.GAME_START,
		"The aim of the game is to become the dominant colony on Mars by extracting resources, " +
		"building units and hindering your foes.\n\n" +
		"Throughout the game you can press Space to skip turns and to open any panels that " +
		"need your attention. Press Esc for the menu (save, load, and turning these tips off).")
