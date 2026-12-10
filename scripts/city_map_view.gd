class_name CityMapView
extends Control

const FONT := preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
var game: Node3D
var hover_id := ""

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

func point(world: Vector3) -> Vector2:
	var scale_factor := minf((size.x-96)/216.0,(size.y-88)/156.0)
	return Vector2(size.x*0.5,size.y*0.55)+Vector2(world.x,world.z-54)*scale_factor

func _hotspots() -> Array:
	var list := [
		{"id":"home","label":"我的家 · "+game.home.room.address,"pos":point(game.home.entrance.position)},
		{"id":"bookshop","label":"榕树街社区书屋","pos":point(CityPopulation.POINTS.bookshop_entry)}
	]
	for stop in CityLayout.STOPS:
		list.append({"id":"stop:"+stop.id,"label":stop.title.split(" · ")[0],"pos":point(stop.point)})
	for id in CityLife.STREET_PLACES:
		list.append({"id":id,"label":game.city_life.street_label(id),"pos":point(game.city_life.street_target(id).position)})
	if game.city_life.photo.destination(game.payroll.minute)==game.city_life.photo.WEST:
		var west: String=game.city_life.photo.WEST
		var anchor := point(game.city_life.street_target(west).position)
		list.append({"id":west,"label":"旧照 · 海风步道","pos":anchor,"anchor":anchor})
	for id in CityCommons.NEIGHBOR_GOALS:
		if game.city_life.appointment_pending(id):
			var anchor := point(game.city_life.street_target(id).position)
			list.append({"id":id,"label":CityCommons.NEIGHBOR_GOALS[id].name+"赴约","pos":anchor+Vector2(-20,15),"anchor":anchor})
	return list

# Reserve the margins for readable, clickable labels around the compact street grid.
func label_rect(id: String) -> Rect2:
	var row: int=["meal_counter","garden_board","talent_desk"].find(id)
	var left := false
	if row<0:
		row=["resident_liang_bo","resident_chen_yu","photo_waterfront"].find(id)
		if row<0: return Rect2()
		left=true
	var width := minf(158.0,size.x*.25)
	var x := 12.0 if left else size.x-width-12.0
	return Rect2(x, size.y*.36+row*34.0, width, 27.0)

func hotspot_at(pos: Vector2) -> String:
	var nearest := ""
	var distance := 18.0
	for spot in _hotspots():
		if label_rect(spot.id).has_point(pos): return spot.id
		var offset := pos.distance_to(spot.pos)
		if offset<distance:
			nearest=spot.id
			distance=offset
	return nearest

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var next := hotspot_at(event.position)
		if next!=hover_id:
			hover_id=next
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var target := hotspot_at(event.position)
		if target!="":
			_navigate_to(target)
			accept_event()

func _navigate_to(target_id: String) -> void:
	navigate(game,target_id)

static func navigate(world: Node3D,target_id: String) -> void:
	if CityCommons.NEIGHBOR_GOALS.has(target_id) and not world.city_life.appointment_pending(target_id): return
	world.story.response.clear_guide()
	world.rental.clear_guide()
	if world.social.outing.has("guiding"): world.social.outing.guiding=false
	world.home.guiding=target_id=="home"
	world.city_life.walk.guiding=false
	world.city_life.guide=target_id if world.city_life.street_label(target_id)!="" else "notice" if target_id=="bookshop" else ""
	world.driving.guide_car=""
	world.transit.waypoint=target_id.trim_prefix("stop:") if target_id.begins_with("stop:") else ""
	world.queue_save()
	world.panels.show_page("")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("192730"))
	# Coastal sea along the northern edge
	var sea_top := point(Vector3(0,0,115)).y
	if sea_top<size.y:
		draw_rect(Rect2(0,sea_top,size.x,size.y-sea_top),Color("1b4b64"))
		draw_line(Vector2(0,sea_top),Vector2(size.x,sea_top),Color("76b2c6"),2.0)
		draw_string(FONT,Vector2(size.x-112,minf(size.y-10,sea_top+20)),"海风湾",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("8ec8dc"))
	# Urban blocks & park grounds
	for area in [
		[Vector3(-56,0,46),Vector2(44,32),Color("263942"),"榕树街"],
		[Vector3(54,0,46),Vector2(44,32),Color("263942"),"东里社区"],
		[Vector3(0,0,58),Vector2(46,28),Color("254740"),"中心绿地"],
		[Vector3(38,0,56),Vector2(20,16),Color("284e42"),"花园"]
	]:
		var p0 := point(area[0]-Vector3(area[1].x*0.5,0,area[1].y*0.5))
		var p1 := point(area[0]+Vector3(area[1].x*0.5,0,area[1].y*0.5))
		draw_rect(Rect2(p0,p1-p0),area[2])
		draw_rect(Rect2(p0,p1-p0),Color(0.45,0.62,0.66,0.22),false,1.0)
		draw_string(FONT,Vector2(p0.x+5,p1.y-5),area[3],HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("7b9ba3"))
	# Office towers A & B
	for tower in [[Vector3(-18,0,-4),Color("4c7894"),"规程科技 A",Vector2(-74,-12)],[Vector3(18,0,-4),Color("94735a"),"自己人网络 B",Vector2(18,-12)]]:
		var tp := point(tower[0])
		draw_rect(Rect2(tp-Vector2(16,9),Vector2(32,18)),tower[1])
		draw_rect(Rect2(tp-Vector2(16,9),Vector2(32,18)),Color("d8e6ec"),false,1.2)
		draw_string(FONT,tp+tower[3],tower[2],HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("e8eff2"))
	# 101 Loop road
	var line := PackedVector2Array()
	for p in game.transit.curve.get_baked_points(): line.append(point(p))
	draw_polyline(line,Color("3b555c"),10,true)
	draw_polyline(line,Color("7aa8a0"),5,true)
	for i in range(CityLayout.STOPS.size()):
		var stop: Dictionary=CityLayout.STOPS[i]
		var p := point(stop.point)
		var hovered: bool=hover_id=="stop:"+str(stop.id)
		if hovered: draw_arc(p,12,0,TAU,24,Color("f7dc92"),2.0)
		draw_circle(p,6.5 if hovered else 5.5,Color("e6c785"))
		draw_string_outline(FONT,p+Vector2(10,-6),stop.title.split(" · ")[0],HORIZONTAL_ALIGNMENT_LEFT,-1,15,3,Color("101b22"))
		draw_string(FONT,p+Vector2(10,-6),stop.title.split(" · ")[0],HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("f7dc92") if hovered else Color.WHITE)
	for car in game.driving.cars:
		draw_rect(Rect2(point(car.position)-Vector2(3,3),Vector2(6,6)),Color("b4bec0") if car.traffic else Color("6ed18f"))
	draw_circle(point(game.transit.bus.position),5.5,Color("eb8e5b"))
	# Player arrow with heading
	var pp := point(game.player.position)
	var arrow := PackedVector2Array()
	for v in [Vector2(0,-9),Vector2(-6,7),Vector2(0,3),Vector2(6,7)]: arrow.append(pp+v.rotated(-game.player.yaw))
	draw_colored_polygon(arrow,Color("63d6ef"))
	draw_rect(Rect2(point(CityResponse.DEPOT)-Vector2(4,4),Vector2(8,8)),Color("83c9bc"))
	draw_string(FONT,point(CityResponse.DEPOT)+Vector2(8,-6),"接收站",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("83c9bc"))
	draw_circle(point(game.response.crew.position),3,Color("83c9bc"))
	var book_p := point(CityPopulation.POINTS.bookshop_entry)
	if hover_id=="bookshop": draw_arc(book_p,12,0,TAU,24,Color("f7dc92"),2.0)
	draw_rect(Rect2(book_p-Vector2(5,5),Vector2(10,10)),Color("eee1bf"))
	draw_string_outline(FONT,book_p+Vector2(-12,-10),"书屋",HORIZONTAL_ALIGNMENT_LEFT,-1,14,3,Color("101b22"))
	draw_string(FONT,book_p+Vector2(-12,-10),"书屋",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("f7dc92") if hover_id=="bookshop" else Color("eee1bf"))
	for spot in _hotspots():
		if not CityLife.STREET_PLACES.has(spot.id) and not spot.has("anchor"): continue
		var color := Color("f7c884") if spot.has("anchor") else Color("8fe0ca")
		if spot.has("anchor"): draw_line(spot.anchor,spot.pos,color,1.5)
		draw_circle(spot.pos,5.0,color)
		if hover_id==spot.id: draw_arc(spot.pos,10,0,TAU,20,color,1.5)
		var rect := label_rect(spot.id)
		var edge := Vector2(rect.end.x if spot.has("anchor") else rect.position.x,rect.get_center().y)
		draw_line(spot.pos,edge,Color(color,.5),1)
		draw_rect(rect,Color("263c47") if hover_id==spot.id else Color("1e313d"))
		draw_rect(rect,Color(color,.65),false,1)
		draw_string(FONT,rect.position+Vector2(8,18),spot.label,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-12,14,color)
	var home_p := point(game.home.entrance.position)
	if hover_id=="home": draw_arc(home_p,14,0,TAU,24,Color("f7dc92"),2.0)
	draw_home(self,home_p,"我的家")
	# Top legend bar with dark pill backing
	draw_rect(Rect2(0,0,size.x,32),Color(0.05,0.08,0.10,0.82))
	draw_string(FONT,Vector2(12,21),"N ↑   蓝：你   橙：101   绿：共享车   金屋：家   ·   点击街区地点或赴约标记即可步行导航",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("dce8ee"))
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.32,0.46,0.52,0.55),false,1.5)

static func draw_home(canvas: CanvasItem,at: Vector2,label: String) -> void:
	var color := Color("ffe0a0")
	canvas.draw_rect(Rect2(at-Vector2(7,2),Vector2(14,11)),Color("25343c"))
	canvas.draw_rect(Rect2(at-Vector2(6,1),Vector2(12,9)),color,false,2)
	canvas.draw_polyline(PackedVector2Array([at+Vector2(-8,0),at+Vector2(0,-7),at+Vector2(8,0)]),color,2,true)
	canvas.draw_line(at+Vector2(0,3),at+Vector2(0,8),color,3)
	canvas.draw_string_outline(FONT,at+Vector2(10,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,3,Color("172128"))
	canvas.draw_string(FONT,at+Vector2(10,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
