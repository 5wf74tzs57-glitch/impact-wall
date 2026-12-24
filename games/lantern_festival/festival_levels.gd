class_name FestivalLevels
extends RefCounted
## The levels, as plain data. Adding one needs no new code.
##
## Positions are in meters: x is left/right, y is the piece's BOTTOM above the
## ground, z is depth (positive = closer to the player). 0,0,0 is the middle of
## the stage.
##
## pieces:  [kind, x, y, z, width, height, depth]
## lanterns: [x, y, z]
## scenery: [x, y, z, width, height, depth]  fixed stone that never moves and
##          doesn't count toward destruction
## ropes:   lines [from, to], knots to aim at, which lanterns (by number) it
##          holds, and which pieces (by number) it's tied to

const LANTERN_SIZE := Vector3(0.4, 0.5, 0.4)

const P := FestivalPiece.Kind.PAPER
const B := FestivalPiece.Kind.BAMBOO
const T := FestivalPiece.Kind.TIMBER

const LEVELS := [
	{
		"name": "Timber!", "arrows": 2,
		"hint": "Knock out what's holding it up",
		"pieces": [
			[T, -0.8, 0.0, 0.0, 0.34, 1.25, 1.1], [T, 0.8, 0.0, 0.0, 0.34, 1.25, 1.1],
			[T, 0.0, 1.25, 0.0, 2.5, 0.28, 1.3],
			[T, -0.62, 1.53, 0.0, 0.3, 1.1, 1.0], [T, 0.62, 1.53, 0.0, 0.3, 1.1, 1.0],
			[T, 0.0, 2.63, 0.0, 2.1, 0.25, 1.15],
		],
		"lanterns": [[-0.65, 2.88, 0.0], [0.0, 2.88, 0.0], [0.65, 2.88, 0.0]],
	},
	{
		"name": "Cut the Rope", "arrows": 2,
		"hint": "Aim for a knot",
		"pieces": [
			[T, -2.6, 0.0, 0.0, 0.34, 2.9, 0.5], [T, 2.6, 0.0, 0.0, 0.34, 2.9, 0.5],
			[T, 0.0, 2.9, 0.0, 5.9, 0.22, 0.5],
			[B, -1.6, 3.12, 0.0, 0.5, 0.3, 0.4], [B, 1.6, 3.12, 0.0, 0.5, 0.3, 0.4],
		],
		"lanterns": [[-1.5, 1.75, 0.0], [0.0, 1.75, 0.0], [1.5, 1.75, 0.0]],
		"scenery": [[0.0, 0.0, 0.0, 4.0, 0.3, 1.2]],
		"ropes": [{
			"lines": [
				[Vector3(-2.6, 2.7, 0.3), Vector3(2.6, 2.7, 0.3)],
				[Vector3(-1.5, 2.7, 0.3), Vector3(-1.5, 2.25, 0.0)],
				[Vector3(0.0, 2.7, 0.3), Vector3(0.0, 2.25, 0.0)],
				[Vector3(1.5, 2.7, 0.3), Vector3(1.5, 2.25, 0.0)],
			],
			"knots": [Vector3(-2.6, 2.7, 0.3), Vector3(2.6, 2.7, 0.3)],
			"holds": [0, 1, 2], "tied_to": [0, 1],
		}],
	},
	{
		"name": "Catching Fire", "arrows": 2,
		"hint": "A broken lantern lights what it lands on",
		"pieces": [
			[T, -3.2, 0.0, -0.65, 0.3, 2.7, 0.5], [T, -1.15, 0.0, -0.65, 0.3, 2.7, 0.5],
			[T, -2.17, 2.7, -0.5, 2.5, 0.22, 1.1],
			[P, -1.95, 0.0, 0.0, 1.88, 0.6, 0.8],
			[B, -0.85, 0.0, 0.4, 0.3, 1.6, 0.3], [B, 2.0, 0.0, 0.4, 0.3, 1.6, 0.3],
			[B, -0.85, 0.0, -0.2, 0.3, 1.6, 0.3], [B, 2.0, 0.0, -0.2, 0.3, 1.6, 0.3],
			[B, 0.58, 1.6, 0.1, 3.4, 0.25, 1.1],
		],
		"lanterns": [[-2.1, 1.55, 0.0], [-0.4, 1.85, 0.1], [0.58, 1.85, 0.1], [1.56, 1.85, 0.1]],
		"ropes": [{
			"lines": [[Vector3(-2.1, 2.7, 0.0), Vector3(-2.1, 2.05, 0.0)]],
			"knots": [Vector3(-2.1, 2.4, 0.0)],
			"holds": [0], "tied_to": [2],
		}],
	},
]
