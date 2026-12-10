extends "res://tests/review_lin_lan.gd"
## Production actors, their real interview props, and main-scene office lighting.
const WAVE := "res://build/wave10-full-office-cast/"
const ROLES10 := ["b_hr","a_boss","b_boss","a_group"]

func write_frame(im:Image,path:String)->void:
	check(im.get_size()==Vector2i(1920,1200) and im.save_png(WAVE+path)==OK,path)

func team(firm:String,roles:Array,file:String)->void:
	var at:=OfficeRooms.space(game,firm).to_global(Vector3(0,0,-4))
	var count:=roles.size()
	for i in count:
		var actor=game.player if roles[i]=="player" else game.npc_for_role(roles[i])
		var x:float=(i-(count-1)*.5)*.715
		place(actor,at+Vector3(x,0,absf(x)*.08),PI-x*.09)
	write_frame(await frame(at+Vector3.UP*.96,Vector3(0,.12,5.12 if count>4 else 3.80),33),file)

func write_grid(images:Array,file:String)->void:
	var sheet:=Image.create_empty(1920,1200,false,Image.FORMAT_RGB8)
	for i in images.size():
		var tile:Image=images[i]
		tile.convert(Image.FORMAT_RGB8)
		tile.resize(960,600,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(tile,Rect2i(0,0,960,600),Vector2i(i%2*960,floori(i/2.)*600))
	write_frame(sheet,file)

func interview_picture(firm:String,action:String,clip:String,phase:float)->Image:
	var host:OfficeNPC=game.npc_for_role(InterviewFlow.HOSTS[action])
	game.interviews.schedule(action)
	var session:Dictionary=game.interviews.sessions[firm]
	session.call_stage="room";session.status="active";session.step=2 if clip=="box_message" or action=="interview_boss" else 1
	sit_host(host,clip,phase)
	game.interviews.update_props()
	host.visual.animation.advance(0)
	var phone:=OfficeRooms.object(game,firm,"InterviewPhone"+firm.to_upper())
	check(phone.visible and phone.global_position.distance_to(host.visual.contacts.palm("L").origin)<.12,"Real interview phone reached "+host.stable_id)
	var at:=host.global_position
	var im:=await frame(at+Vector3(.02,.96,.16),Vector3(.94,.41,1.46),45)
	game.interviews.interrupt()
	game.interviews.sessions.erase(firm)
	game.interviews.update_props()
	return im

func run()->void:
	var only:="--sample-only" in OS.get_cmdline_user_args()
	if not "--isolated-startup" in OS.get_cmdline_user_args() or not only and DisplayServer.get_name()=="headless":
		quit(2);return
	view=SubViewport.new()
	view.size=Vector2i(1920,1200)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	game=preload("res://scenes/main.tscn").instantiate()
	view.add_child(game)
	for i in 12: await physics_frame
	game.payroll.minute=540
	game.update_daylight()
	game.process_mode=Node.PROCESS_MODE_DISABLED
	for layer in game.find_children("*","CanvasLayer",true,false):layer.hide()
	for label in game.find_children("*","Label3D",true,false):label.hide()
	camera=Camera3D.new()
	view.add_child(camera)
	for role in ROLES10:
		var person:OfficeNPC=game.npc_for_role(role)
		var id:=person.visual.cast_id
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WAVE+id))
		sample_cast(person,"res://assets/characters/cast/"+id+".glb",WAVE+id+"/motion.json")
		place(person,person.home,0)
	if not only:
		await team("a",["player","a_hr","a_friend","a_lead","a_group","a_boss"],"01_company_a_all5.png")
		await team("b",["player","b_hr","b_friend","b_boss"],"02_company_b_all4.png")
		var images:=[]
		for role in ROLES10:
			var person:OfficeNPC=game.npc_for_role(role)
			var at:=OfficeRooms.space(game,person.company).to_global(Vector3(0,0,-4))
			for npc in game.npcs:
				if npc!=person:npc.global_position=npc.home
			game.player.position=at+Vector3.LEFT*4
			place(person,at,PI-(.61 if role=="a_group" else .35))
			images.append(await frame(at+Vector3.UP*(person.visual.standing_height-.28),Vector3(.02,.03,1.20),34))
		write_grid(images,"03_new_four_closeups.png")
		images.clear()
		images.append(await interview_picture("b","interview_b","box_message",.66))
		var xu:OfficeNPC=game.npc_for_role("a_group")
		var center:=OfficeRooms.space(game,"a").to_global(Vector3(0,0,-4))
		place(xu,center,PI-.41,"walk",.24)
		images.append(await frame(center+Vector3.UP*.87,Vector3(.05,.10,3.30),34))
		images.append(await interview_picture("a","interview_boss","phone_reply",.51))
		var boss:OfficeNPC=game.npc_for_role("b_boss")
		var b:=OfficeRooms.space(game,"b").to_global(Vector3(0,0,-4))
		place(boss,b,PI+.48,"talk",.43)
		boss.visual.set_facial_expression({"mouth_open":.37})
		images.append(await frame(b+Vector3.UP*1.30,Vector3(-.08,.04,1.95),36))
		write_grid(images,"04_office_actions.png")
	view.queue_free()
	await process_frame
	print("FULL_OFFICE_REVIEW failures=",errors)
	quit(errors)
