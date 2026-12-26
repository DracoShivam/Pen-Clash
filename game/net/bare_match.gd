class_name BareMatch
extends RefCounted
## Runs a match with no camera, HUD or sound: what the dedicated server does, and what
## automated network tests use as a client.


## Adds a running match under parent and returns it.
static func start(parent: Node, config: MatchConfig) -> MatchController:
	var game := MatchController.new()
	game.name = "Match"
	parent.add_child(game)
	game.setup(config)
	game.start()
	return game
