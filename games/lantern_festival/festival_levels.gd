class_name FestivalLevels
extends RefCounted
## The levels, as plain data. Adding one needs no new code.
##
## Positions are in meters: x is left/right, y is the piece's BOTTOM above the
## ground, z is depth (positive = closer to the player). 0,0,0 is the middle of
## the stage.
##
## pieces:  [kind, x, y, z, width, height, depth]
## lanterns: [x, y, z]  standing on something
## scenery: [x, y, z, width, height, depth]  fixed stone that never moves and
##          doesn't count toward destruction
## ropes:   each brings its own lanterns, and is tied to one piece (by number).
##          Either strung "from" one point "to" another, sagging by "sag", with
##          "hangs" of [how far along 0 to 1, drop in meters]; or hanging
##          straight down "from" a point by "drop", with one lantern.

const LANTERN_SIZE := Vector3(0.4, 0.5, 0.4)

const P := FestivalPiece.Kind.PAPER
const B := FestivalPiece.Kind.BAMBOO
const T := FestivalPiece.Kind.TIMBER
const S := FestivalPiece.Kind.STONE

const LEVELS := [
	{
		"name": "Timber!", "arrows": 3,
		"hint": "Knock out what's holding it up",
		# Two towers, far enough apart that fire rarely jumps between them: one
		# good shot for each leaves an arrow to spare.
		"pieces": [
			[T, -2.4, 0.0, 0.0, 0.26, 1.25, 0.5], [T, -1.2, 0.0, 0.0, 0.26, 1.25, 0.5],
			[T, -1.8, 1.25, 0.0, 1.8, 0.26, 0.9],
			[T, -2.25, 1.51, 0.0, 0.24, 1.1, 0.5], [T, -1.35, 1.51, 0.0, 0.24, 1.1, 0.5],
			[T, -1.8, 2.61, 0.0, 1.5, 0.24, 0.8],
			[T, 1.4, 0.0, 0.0, 0.26, 1.25, 0.5], [T, 2.6, 0.0, 0.0, 0.26, 1.25, 0.5],
			[T, 2.0, 1.25, 0.0, 1.8, 0.26, 0.9],
		],
		"lanterns": [[-2.15, 2.85, 0.0], [-1.45, 2.85, 0.0], [1.6, 1.51, 0.0], [2.4, 1.51, 0.0]],
	},
	{
		"name": "Cut the Rope", "arrows": 3,
		"hint": "Cut it and see what swings",
		# Stone frame, so only the rope matters. Lanterns that fall light the paper.
		"pieces": [
			[S, -2.6, 0.0, 0.0, 0.34, 2.9, 0.7], [S, 2.6, 0.0, 0.0, 0.34, 2.9, 0.7],
			[S, 0.0, 2.9, 0.0, 5.9, 0.22, 0.7],
			[P, -1.0, 0.0, 0.0, 1.0, 0.5, 0.9], [P, 0.0, 0.0, 0.0, 1.0, 0.5, 0.9], [P, 1.0, 0.0, 0.0, 1.0, 0.5, 0.9],
		],
		"lanterns": [],
		"ropes": [
			{"tied_to": 2, "from": Vector3(-2.3, 2.85, 0.0), "to": Vector3(-0.2, 2.85, 0.0), "sag": 0.35,
				"hangs": [[0.3, 0.3], [0.7, 0.3]]},
			{"tied_to": 2, "from": Vector3(0.2, 2.85, 0.0), "to": Vector3(2.3, 2.85, 0.0), "sag": 0.35,
				"hangs": [[0.3, 0.3], [0.7, 0.3]]},
		],
	},
	{
		"name": "Catching Fire", "arrows": 3,
		"hint": "A fallen lantern lights what it lands on",
		# Fire burns through the bamboo legs; the stone pillar is out of its reach.
		"pieces": [
			[T, -3.2, 0.0, -0.65, 0.3, 2.7, 0.5], [T, -1.15, 0.0, -0.65, 0.3, 2.7, 0.5],
			[T, -2.17, 2.7, -0.5, 2.5, 0.22, 1.1],
			[P, -1.95, 0.0, 0.0, 1.88, 0.6, 0.8],
			[B, -0.85, 0.0, 0.4, 0.3, 1.6, 0.3], [B, -0.85, 0.0, -0.2, 0.3, 1.6, 0.3],
			[S, 1.4, 0.0, 0.1, 0.4, 1.6, 0.9],
			[T, 0.28, 1.6, 0.1, 2.8, 0.46, 1.1],
			[S, 2.9, 0.0, 0.1, 0.5, 1.1, 0.7],
		],
		"lanterns": [[-0.7, 2.06, 0.1], [0.28, 2.06, 0.1], [1.26, 2.06, 0.1], [2.9, 1.1, 0.1]],
		"ropes": [{"tied_to": 2, "from": Vector3(-2.1, 2.7, 0.0), "drop": 0.6}],
	},
]
