@tool
class_name MapLandmark
extends MapPiece
# A sight to come upon. Drop it on top of any island and it stands on that
# island. If several islands overlap on the map, it picks the one whose height is
# closest to this piece's "altitude". Off every island, it is left out.

@export_enum("lake", "forest", "village", "castle", "fortress", "mountain", "volcano", "lighthouse", "windmill", "temple", "stone_circle", "statue") var kind: String = "castle":
	set(value):
		kind = value
		refresh()
@export_range(0.0, 1500.0, 5.0, "or_greater", "suffix:ft") var size: float = 0.0:  ## From its middle to its edge. 0 = the usual size.
	set(value):
		size = value
		refresh()
@export var river: bool = false:  ## Lakes only: a river runs out the way the piece is turned and pours off the edge of the island.
	set(value):
		river = value
		refresh()
@export_range(0, 9999) var shape_number: int = 1:  ## Each number is a different shape. Try a few.
	set(value):
		shape_number = value
		refresh()


func draw_plan() -> void:
	z_index = 1  # on top of the island it stands on
	var plan: LandmarkPlan = LandmarkPlan.make(kind, size, 0.0, shape_number)
	plan.paint_ground(self)
	for tree in plan.trees:
		draw_circle(Vector2(tree.x, tree.y), tree.z, Color("47743f"))
	for block in plan.blocks:
		draw_colored_polygon(block["shape"], block["cap"])
	if plan.glow > 0.0:
		draw_circle(Vector2.ZERO, plan.glow, Color("ff7a2c"))
	if river:
		draw_line(Vector2(plan.size, 0), Vector2(plan.size + 500.0, 0), LandmarkPlan.WATER, 40.0)
	label(kind.capitalize(), -plan.size - 24.0, 60)
