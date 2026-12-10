class_name CityPopulation
extends Node3D

const POINTS := {
	"meal_vendor":Vector3(10,0,15.35),"meal_vendor_path":Vector3(7,0,15.9),"meal_vendor_entry":Vector3(7,0,18),
	"meal_entry":Vector3(20,0,18),"meal_queue_path":Vector3(20,0,15.7),"meal_pickup":Vector3(12.7,0,15.7),
	"meal_queue_0":Vector3(14,0,15.7),"meal_queue_1":Vector3(15.6,0,15.7),"meal_queue_2":Vector3(17.2,0,15.7),"meal_queue_3":Vector3(18.8,0,15.7),
	"meal_table_0":Vector3(4,0,20),"meal_table_1":Vector3(6.2,0,20),"meal_table_2":Vector3(16,0,20),"meal_table_3":Vector3(10,0,20),
	"meal_walk_0":Vector3(4,0,18),"meal_walk_1":Vector3(6.2,0,18),"meal_walk_2":Vector3(16,0,18),"meal_walk_3":Vector3(10,0,18),
	"office_out":Vector3(3,0,5),"office_in":Vector3(3,0,18),"office_east":Vector3(24,0,18),
	"office":Vector3(-24,0,18),"south":Vector3(0,0,18),"center":Vector3(0,0,58),
	"west_path":Vector3(-64,0,58),"shop_walk":Vector3(-56,0,52),"bookshop":Vector3(-58,0,44),
	"west_in":Vector3(-68,0,58),"west_out":Vector3(-84,0,58),"market":Vector3(-94,0,58),
	"homes":Vector3(58,0,58),"garden":Vector3(42,0,54),"east_in":Vector3(68,0,58),
	"east_out":Vector3(84,0,58),"east_garden":Vector3(86,0,68),
	"north_in":Vector3(0,0,97),"north_out":Vector3(0,0,112),
	"sea_west":Vector3(-28,0,116),"sea_east":Vector3(28,0,116),
	"bookshop_entry":Vector3(-52,0,41),"bookshop_room":Vector3(-52,0,35),
	"reading_west":Vector3(-54,0,31),"reading_center":Vector3(-52,0,31),"reading_east":Vector3(-49.5,0,31),
	"paper_west":Vector3(-56.5,0,30.5),"paper_center":Vector3(-54.3,0,30),"paper_east":Vector3(-52.9,0,28.6),
	"garden_west":Vector3(36,0,56),"garden_center":Vector3(38,0,58),"garden_east":Vector3(40,0,56),
	"commons_south":Vector3(0,0,40.5),"commons_north":Vector3(0,0,83.5),
	"commons_west_hub":Vector3(-18,0,40.5),"commons_east_hub":Vector3(18,0,40.5),"commons_north_hub":Vector3(-16,0,83.5),
	"commons_west_0":Vector3(-20,0,36.35),"commons_west_1":Vector3(-16,0,36.35),
	"commons_east_0":Vector3(16,0,36.35),"commons_east_1":Vector3(20,0,36.35),
	"commons_north_0":Vector3(-18,0,79.35),"commons_north_1":Vector3(-14,0,79.35),
	"service_entry":Vector3(16,0,72),"service_hall":Vector3(16,0,76),
	"bus_office_exit":Vector3(-6,0,12.5),"bus_office_clear":Vector3(-2.5,0,12.5),"bus_office_walk":Vector3(-2.5,0,15.5),
	"bus_office_0":Vector3(-5,0,14.7),"bus_office_1":Vector3(-6.2,0,14.7),"bus_office_2":Vector3(-7.4,0,14.7),
	"bus_market_0":Vector3(-69,0,60),"bus_market_1":Vector3(-69,0,61.1),"bus_market_2":Vector3(-69,0,62.2),
	"bus_waterfront_0":Vector3(-4,0,96.7),"bus_waterfront_1":Vector3(-5.1,0,96.7),"bus_waterfront_2":Vector3(-6.2,0,96.7),
	"bus_homes_0":Vector3(69,0,56),"bus_homes_1":Vector3(69,0,54.9),"bus_homes_2":Vector3(69,0,53.8)
}
const LINKS := [["office_out","office_in"],["office_in","south"],["office_in","office_east"],["south","office_east"],["office","south"],["south","center"],["center","west_path"],["west_path","shop_walk"],["shop_walk","bookshop"],["west_path","west_in"],["west_in","west_out"],["west_out","market"],["center","homes"],["center","garden"],["garden","homes"],["homes","east_in"],["east_in","east_out"],["east_out","east_garden"],["center","north_in"],["north_in","north_out"],["north_out","sea_west"],["north_out","sea_east"],["bookshop","bookshop_entry"],["bookshop_entry","bookshop_room"],["bookshop_room","reading_west"],["bookshop_room","reading_center"],["bookshop_room","reading_east"],["bookshop_room","paper_west"],["bookshop_room","paper_center"],["bookshop_room","paper_east"],["garden","garden_west"],["garden","garden_center"],["garden","garden_east"],["south","commons_south"],["commons_south","center"],["center","commons_north"],["commons_north","north_in"],["commons_south","commons_west_hub"],["commons_south","commons_east_hub"],["commons_north","commons_north_hub"],["commons_west_hub","commons_west_0"],["commons_west_hub","commons_west_1"],["commons_east_hub","commons_east_0"],["commons_east_hub","commons_east_1"],["commons_north_hub","commons_north_0"],["commons_north_hub","commons_north_1"],["bus_office_exit","bus_office_clear"],["bus_office_clear","bus_office_walk"],["bus_office_walk","south"]]
const CROSSINGS := {"market":["west_in","west_out"],"homes":["east_in","east_out"],"waterfront":["north_in","north_out"],"office":["office_out","office_in"]}
const MEAL_LINKS := [["south","meal_walk_0"],["meal_walk_0","meal_walk_1"],["meal_walk_1","meal_vendor_entry"],["meal_vendor_entry","meal_walk_3"],["meal_walk_3","meal_walk_2"],["meal_walk_2","meal_entry"],["meal_entry","office_east"],["meal_vendor_entry","meal_vendor_path"],["meal_vendor_path","meal_vendor"],["meal_entry","meal_queue_path"],["meal_queue_path","meal_queue_3"],["meal_queue_3","meal_queue_2"],["meal_queue_2","meal_queue_1"],["meal_queue_1","meal_queue_0"],["meal_queue_0","meal_pickup"],["meal_pickup","meal_walk_2"], ["meal_walk_0","meal_table_0"],["meal_walk_1","meal_table_1"],["meal_walk_2","meal_table_2"],["meal_walk_3","meal_table_3"]]
const TITLES := {"office":"下班路","bookshop":"社区书屋门口","market":"榕树街广场","homes":"东里社区","garden":"社区花园","east_garden":"东里东街","sea_west":"海风步道西段","sea_east":"海风步道东段","reading_west":"书屋阅览区","reading_center":"书屋阅览区","reading_east":"书屋阅览区"}
const PROFILES := [
	["zhou_ning","周宁","casual","homes"],["chen_yu","陈雨","office_female","garden"],
	["liang_bo","梁伯","casual","market"],["lin_qiao","林巧","office_female","bookshop"],
	["xu_hang","许航","office","office"],["song_an","宋安","casual","sea_west"],
	["he_yue","何悦","office_female","sea_east"],["wu_fan","吴帆","office","east_garden"],
	["zhao_lin","赵林","casual","south"],["tang_ke","唐可","office_female","shop_walk"],
	["lu_yang","陆扬","office","west_path"],["su_wan","苏晚","office_female","north_out"]
]
const PLANS := [["commons_west_0","bookshop","commons_east_0","office","market","commons_west_1"],["garden","commons_north_0","bookshop","commons_east_1","market","commons_north_1"],["commons_west_0","sea_east","commons_north_1","market","garden","commons_east_1"],["homes","east_garden","homes","office"]]
var game: Node3D
var residents: Array[CityResident]=[]
var graph := AStar3D.new()
var point_ids: Array=[]
var crossings := {}
var crossing_offsets := {}

func _ready() -> void:
	name="CityPopulation"
	point_ids=POINTS.keys()
	for i in range(point_ids.size()): graph.add_point(i,POINTS[point_ids[i]])
	for link in LINKS: graph.connect_points(point_ids.find(link[0]),point_ids.find(link[1]))
	for link in MEAL_LINKS: graph.connect_points(point_ids.find(link[0]),point_ids.find(link[1]))
	graph.connect_points(point_ids.find("center"),point_ids.find("service_entry"))
	graph.connect_points(point_ids.find("service_entry"),point_ids.find("service_hall"))
	for stop in range(4):
		for slot in range(3): graph.connect_points(point_ids.find(["south","west_in","north_in","east_in"][stop]),point_ids.find(CityPassengers.wait_node(stop,slot)))
	for id in CROSSINGS:
		var ends: Array=CROSSINGS[id]
		var middle: Vector3=(POINTS[ends[0]]+POINTS[ends[1]])/2
		crossing_offsets[id]=game.transit.curve.get_closest_offset(middle)
		crossings[id]={"people":false,"remaining":0.0,"opened":false}
		var across_x: bool=absf(POINTS[ends[1]].x-POINTS[ends[0]].x)>1
		for i in range(10):
			var pos: Vector3=middle+Vector3((i-4.5)*1.2,0.022,0) if across_x else middle+Vector3(0,0.022,(i-4.5)*1.2)
			Shapes.box(self,Vector3(.65,.015,3) if across_x else Vector3(3,.015,.65),pos,Color("dddacb"))
	for i in range(PROFILES.size()):
		var person := CityResident.new()
		person.population=self
		person.game=game
		person.index=i
		person.stable_id="resident_"+PROFILES[i][0]
		person.title=PROFILES[i][1]+" · 街区居民"
		person.position=POINTS[PROFILES[i][3]]+Vector3(.65 if i%2==0 else -.65,0,.6)
		person.from_node=PROFILES[i][3]
		residents.append(person)
		add_child(person)

func time_phase() -> int:
	var minute: int=game.payroll.minute%1440
	return 3 if minute<360 or minute>=1260 else 0 if minute<720 else 1 if minute<1020 else 2

func destination(person: CityResident) -> String:
	var choices: Array=PLANS[time_phase()]
	var next: String=choices[(person.index+person.journey)%choices.size()]
	if next==person.destination: next=choices[(person.index+person.journey+1)%choices.size()]
	if next=="bookshop" and game.city_life and game.city_life.is_open(): next=CityLife.INDOOR[person.index%3]
	if next.begins_with("commons_") and game.commons: next=game.commons.reserve(person,next)
	return game.passengers.prepare(person,next) if game.passengers else next

func closest(point: Vector3) -> String:
	return point_ids[graph.get_closest_point(point)]

func path(from: Vector3,to: String) -> Array[String]:
	var result: Array[String]=[]
	for id in graph.get_id_path(graph.get_closest_point(from),point_ids.find(to)): result.append(point_ids[id])
	return result

func crossing_for(from: String,to: String) -> String:
	for id in CROSSINGS:
		var ends: Array=CROSSINGS[id]
		if from in ends and to in ends and from!=to: return id
	return ""

func waiting(id: String) -> bool:
	for npc in game.npcs:
		if npc.available() and npc.street_request==id: return true
	if game.response and (game.response.requests(id) or game.response.closed(id)): return true
	for person in residents:
		if person.available() and person.crossing=="" and person.requested_crossing()==id: return true
	return false

func occupied(id: String) -> bool:
	for npc in game.npcs:
		if npc.care_state not in ["away","carried"] and CityFootRoutes.crossing_at(npc.position)==id: return true
	if game.response and (game.response.occupied(id) or game.response.closed(id)): return true
	for person in residents:
		if person.crossing==id: return true
	return false

func _physics_process(delta: float) -> void:
	for id in crossings:
		var gate: Dictionary=crossings[id]
		gate.remaining=maxf(0,gate.remaining-delta)
		if not gate.people:
			if gate.remaining==0 and waiting(id):
				gate.people=true
				gate.opened=false
		elif not gate.opened:
			if safe_to_cross(id): gate.opened=true; gate.remaining=4.0
		elif gate.remaining==0 and not occupied(id):
			# Close admission, drain the crossing, then reserve seven seconds for traffic.
			gate.people=false
			gate.opened=false
			gate.remaining=7.0

func may_cross(id: String) -> bool:
	if game.response and game.response.closed(id): return false
	var gate: Dictionary=crossings[id]
	return gate.people and gate.opened and gate.remaining>0 and safe_to_cross(id)

func route_gap(id: String,offset: float) -> float:
	var length: float=game.transit.curve.get_baked_length()
	var distance: float=fposmod(crossing_offsets[id]-offset,length)
	return distance if distance<length/2 else distance-length

func safe_to_cross(id: String) -> bool:
	var vehicles: Array=[game.transit.bus]+game.driving.cars
	var ends: Array=CROSSINGS[id]
	for vehicle in vehicles:
		if vehicle==game.transit.bus or vehicle.traffic:
			var is_bus: bool=vehicle==game.transit.bus
			var speed: float=game.transit.speed if is_bus else vehicle.speed
			var distance := route_gap(id,game.transit.distance if is_bus else vehicle.route_distance)
			var half_length := 3.6 if is_bus else 2.2
			var braking := CityTransit.ACCELERATION if is_bus else CityCar.BRAKING
			var approach := maxf(13.0,speed*speed/(2*braking)+3.5)
			if distance> -half_length-1 and distance<half_length+1.5: return false
			if distance>=half_length+1.5 and distance<half_length+approach and speed>.25: return false
		else:
			# A parked or player-driven car can approach from any direction.
			var future: Vector3=vehicle.position-vehicle.basis.z*vehicle.speed*2.0
			var near := Geometry3D.get_closest_points_between_segments(POINTS[ends[0]],POINTS[ends[1]],vehicle.position,future)
			if near[0].distance_to(near[1])<3.0: return false
	return true

func speed_limit(offset: float,braking: float,front: float) -> float:
	var limit := INF
	for id in crossings:
		if not crossings[id].people and not occupied(id): continue
		var distance := route_gap(id,offset)
		# Vehicles already over the line must clear it instead of deadlocking on it.
		if distance>front+1.5 and distance<24:
			limit=minf(limit,sqrt(2*braking*maxf(0,distance-front-2.5)))
	return limit

func alarm(victim: Node3D,action: int) -> void:
	for person in residents:
		if person==victim or not person.available() or person.last_alarm==action: continue
		if person.position.distance_to(victim.position)>12 or not game.can_see(person,victim): continue
		person.last_alarm=action
		person.witnessed+=1
		person.avoid(game.player.position)
	game.queue_save()

func refuge(person: CityResident,threat: Vector3) -> String:
	var best := closest(person.position)
	var score := -INF
	for id in TITLES:
		var distance: float=person.position.distance_to(POINTS[id])
		if distance>45: continue
		var candidate: float=POINTS[id].distance_to(threat)-distance*.5
		if candidate>score: best=id; score=candidate
	return best

func talk(person: CityResident) -> void:
	if not person.available(): game.response.open_person(person); return
	if person.crossing!="": game.say("先让对方走到路边。"); return
	if person.fear>0: game.say("对方正在避开危险。"); return
	game.close_interaction()
	game.speaker=person
	person.state="talking"
	person.met=true
	var text := person.title.split(" · ")[0]+"："+("又见面了。" if person.conversations>0 else "你好。")
	if game.response.cases.get(person.stable_id,{}).get("reporter")=="player": text+="我记得你叫来了街区救助。"
	if person.hits>0: text+="上次你动过手，我还记得。" if not person.apologized else "道歉我听到了，让我缓一缓。"
	elif person.witnessed>0: text+="刚才那场冲突让我有点担心。"
	elif game.passengers and game.passengers.trips.has(person.stable_id): text+=game.passengers.description(person)
	else: text+="我常在这里歇一会儿。" if game.commons.sitting(person) else "我准备去"+TITLES.get(person.destination,"街口")+"。"
	game.conversation={"text":text,"choices":[["附近有什么地方可以走走？","resident_places"],["那你先忙，回头见","resident_bye"]]}
	if person.hits>0 and not person.apologized: game.conversation.choices.push_front(["为之前动手道歉","resident_apology"])
	text+=game.commons.memory_line(person)
	game.conversation.text=text
	game.commons.options(person)
	var walk_options: Dictionary=game.city_life.walk.options(person)
	if not walk_options.is_empty() and (person.hits==0 or person.apologized):
		game.conversation=walk_options
		if game.city_life.walk.paused: game.commons.goal_options(person)
		elif game.commons.meeting_window(person.stable_id):
			game.conversation.text+="\n"+game.commons.goal_status(person.stable_id)+"要赴约，可以先暂停一起走访。"
	else: game.commons.goal_options(person)
	game.city_life.photo.offer(game,person)
	if CityLife.Portfolio.can_give(game,person): game.conversation.choices.append(["把复印装框的老照片送还梁伯","resident_give_photo"])
	game.queue_save()

func answer(person: CityResident,action: String) -> void:
	if action.begins_with("photo_"): game.city_life.photo.handle(game,person,action); return
	if action=="resident_give_photo": CityLife.Portfolio.give(game,person); return
	if action.begins_with("neighbor_"): game.commons.goal_answer(person,action); return
	if action.begins_with("commons_"): game.commons.answer(person,action); return
	if action.begins_with("response_"): game.response.answer(person,action); return
	if action.begins_with("walk_"): game.city_life.walk.answer(person,action); return
	if not person.available(): game.close_interaction(); return
	person.conversations+=1
	if action=="resident_places":
		game.conversation={"text":person.title.split(" · ")[0]+"："+game.city_life.resident_line(person)+"沿中间步道往北，过斑马线就是海边。过街先看车。","choices":[["谢谢，回头见","resident_bye"]]}
	elif action=="resident_apology":
		person.apologized=true
		game.conversation={"text":person.title.split(" · ")[0]+"：希望不会再发生。我先回去休息。","choices":[["好","resident_bye"]]}
	else: game.close_interaction()
	game.queue_save()

func snapshot() -> Dictionary:
	var people := {}
	for person in residents: people[person.stable_id]=person.snapshot()
	return {"schema":2,"people":people,"crossings":crossings.duplicate(true),"passengers":game.passengers.snapshot()}

func valid(data: Variant,version: int=SaveGame.VERSION,transit: Dictionary={}) -> bool:
	if not data is Dictionary or (data.get("schema")!=2 and (version>=23 or data.get("schema")!=1)) or not data.get("people") is Dictionary or not data.get("crossings") is Dictionary: return false
	if data.people.size()!=residents.size(): return false
	for id in data.crossings:
		if not CROSSINGS.has(id): return false
	var passenger_data: Variant=data.get("passengers",{}) if version>=23 else {"schema":1,"trips":{}}
	if not passenger_data is Dictionary or not passenger_data.get("trips") is Dictionary: return false
	for person in residents:
		var trip: Variant=passenger_data.trips.get(person.stable_id,{})
		if not trip is Dictionary: return false
		if not person.valid(data.people.get(person.stable_id),trip.get("stage")=="riding"): return false
	if not game.passengers.valid(passenger_data,data.people,game.transit.snapshot() if transit.is_empty() else transit): return false
	for id in crossings:
		# v19 and earlier have only the three outer crossings.
		if id=="office" and version<20 and not data.crossings.has(id): continue
		var gate: Variant=data.crossings.get(id)
		if not gate is Dictionary or not gate.get("people") is bool or not gate.get("opened") is bool: return false
		if not number(gate.get("remaining"),0,7) or gate.opened and not gate.people: return false
	return true

static func number(value: Variant,minimum: float,maximum: float,integer: bool=false) -> bool:
	return (value is int or value is float) and is_finite(value) and value>=minimum and value<=maximum and (not integer or value==floor(value))

func restore(data: Dictionary) -> void:
	for id in crossings: crossings[id]=data.get("crossings",{}).get(id,{"people":false,"remaining":0.0,"opened":false}).duplicate(true)
	for person in residents: person.restore(data.get("people",{}).get(person.stable_id,{}))
