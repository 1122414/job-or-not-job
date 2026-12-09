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
		{"id":"bookshop","label":"社区书屋","pos":point(CityPopulation.POINTS.bookshop_entry)}
	]
	for stop in CityLayout.STOPS:
		list.append({"id":"stop:"+stop.id,"label":stop.title.split(" · ")[0],"pos":point(stop.point)})
	return list

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var prev := hover_id
		hover_id=""
		for spot in _hotspots():
			if event.position.distance_to(spot.pos)<=18:
				hover_id=spot.id
				break
		if hover_id!=prev: queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for spot in _hotspots():
			if event.position.distance_to(spot.pos)<=18:
				_navigate_to(spot.id)
				accept_event()
				return

func _navigate_to(target_id: String) -> void:
	game.story.response.clear_guide()
	game.rental.clear_guide()
	game.home.guiding=target_id=="home"
	game.city_life.walk.guiding=false
	game.city_life.guide="notice" if target_id=="bookshop" else ""
	game.driving.guide_car=""
	game.transit.waypoint=target_id.trim_prefix("stop:") if target_id.begins_with("stop:") else ""
	game.queue_save()
	game.panels.show_page("")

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
	var home_p := point(game.home.entrance.position)
	if hover_id=="home": draw_arc(home_p,14,0,TAU,24,Color("f7dc92"),2.0)
	draw_home(self,home_p,"我的家")
	# Top legend bar with dark pill backing
	draw_rect(Rect2(0,0,size.x,32),Color(0.05,0.08,0.10,0.82))
	draw_string(FONT,Vector2(12,21),"N ↑   蓝：你   橙：101   绿：共享车   金屋：家   ·   直接点击站点/书屋/家即可导航",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("dce8ee"))
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.32,0.46,0.52,0.55),false,1.5)

static func draw_home(canvas: CanvasItem,at: Vector2,label: String) -> void:
	var color := Color("ffe0a0")
	canvas.draw_rect(Rect2(at-Vector2(7,2),Vector2(14,11)),Color("25343c"))
	canvas.draw_rect(Rect2(at-Vector2(6,1),Vector2(12,9)),color,false,2)
	canvas.draw_polyline(PackedVector2Array([at+Vector2(-8,0),at+Vector2(0,-7),at+Vector2(8,0)]),color,2,true)
	canvas.draw_line(at+Vector2(0,3),at+Vector2(0,8),color,3)
	canvas.draw_string_outline(FONT,at+Vector2(10,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,3,Color("172128"))
	canvas.draw_string(FONT,at+Vector2(10,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
