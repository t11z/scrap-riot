class_name AiExperience
extends RefCounted
## Who does well against whom, the way somebody knows it who has played for a
## while. Written by tools/experience.gd; nothing to change by hand.

## A row and a column for each kind, in the order of SimDefs: what is left of
## the first one after a fight against the second at equal cost, in
## hundredths. Below nought it is the second one who is left.
const LEFT: Array = [
	[0, -48, 8, -15, 60, 70, -50, 0, -13, 0, -69],  # rabauken
	[48, 0, -54, 36, 54, 74, 54, 0, 48, 0, -79],  # blechkarren
	[-8, 54, 0, 8, 70, 54, -71, 0, -50, 0, -69],  # dosenwerfer
	[15, -36, -8, 0, 73, 80, 80, 0, 50, 0, -54],  # buggy
	[-60, -54, -70, -73, 0, 62, 38, 0, 49, 0, -81],  # rollbrett
	[-70, -74, -54, -80, -62, 0, -85, 0, -45, 0, -76],  # stoersender
	[50, -54, 71, -80, -38, 85, 0, 0, 70, 0, 70],  # magnetkran
	[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],  # drohne
	[13, -48, 50, -50, -49, 45, -70, 0, 0, 0, 68],  # katapult
	[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],  # reifenwall
	[69, 79, 69, 54, 81, 76, -70, 0, -68, 0, 0],  # toasterturm
]


## From 1, beats it without a scratch, to -1.
static func edge(kind: int, other: int) -> float:
	return float(LEFT[kind][other]) * 0.01
