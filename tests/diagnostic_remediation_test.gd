extends SceneTree

var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		push_error("REMEDIATION_CHECK_FAILED: "+msg)
		failures+=1

func run() -> void:
	var game: Node3D=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in range(10): await physics_frame

	# 1. Performance caching & lighting proximity
	check(Shapes.shared_material(Color("abcdef"))==Shapes.shared_material(Color("abcdef")),"Shapes shared_material caches identical color")
	check(game.hud.panel_style()==game.hud.panel_style(),"HUD caches StyleBoxFlat without per-frame allocations")
	check(game.environment.glow_enabled,"Global Glow/Bloom enabled")
	check(game.get_node_or_null("SkyCloudLayer")!=null,"High-altitude procedural cloud layer exists")

	# 2. Unified typography across HUD & all pages
	check(game.hud.font!=ThemeDB.fallback_font,"HUD uses unified CJK font")
	for page in ["journal","city","messages","rental","people","help"]:
		game.panels.show_page(page)
		await process_frame
		check(game.panels.view.theme.default_font!=null,"Page uses unified CJK font: "+page)
	game.panels.show_page("")

	# 3. Rental viewing hosts (HumanVisual) present at all 3 locations
	check(game.rental.points.size()==3,"3 rental viewing locations exist")
	for pt in game.rental.points:
		var has_human := false
		for c in pt.get_children():
			if c is HumanVisual: has_human=true
		check(has_human,"Rental point has visible HumanVisual host: "+pt.stable_id)

	# 4. SocialLife expanded profiles & distinct listen vs boundary branches
	check(SocialLife.PROFILES.size()>=10,"SocialLife covers full office roster")
	var friend: OfficeNPC=game.npc_for_role("a_friend")
	check(friend!=null,"a_friend exists")
	game.social.meet(friend)
	game.social.outing={"person":friend.stable_id,"kind":"tea","stage":"sharing","elapsed":0.0}
	var aff_before: int=friend.affinity
	var trust_before: int=int(game.social.state(friend).trust)
	game.social.handle("people_boundary",friend)
	check(friend.affinity==aff_before+4 and int(game.social.state(friend).trust)==trust_before+8,"people_boundary applies distinct affinity(+4)/trust(+8)")

	# 5. Offline zero-barrier FreeChat fallback without API key
	game.story.start_new()
	var mentor: AutumnStoryPoint=game.story.points[0]
	game.player.position=mentor.position+Vector3(0,0,1.2)
	game.free_chat.endpoint=FreeChat.DEFAULT_ENDPOINT
	game.free_chat.api_key=""
	game.free_chat.open(mentor)
	check(game.free_chat.send("老师，实习和论文我想好好谈谈"),"Offline FreeChat replies seamlessly without cloud API key")
	check(game.free_chat.reply_text!="" and game.free_chat.notice.contains("本地角色回应"),"Offline reply populated with helpful notice")
	game.free_chat.close()

	# 6. WorkEvents weekly micro-events + epilogue paths + save/restore validity
	game.story.data.phase="internship"
	game.player.position=AutumnStory.STREET_SPAWN
	game.career.facts["a_join"]=true
	game.career.employer="a"
	game.story.data.started_at=game.payroll.minute
	game.story.data.review_at=game.story.data.started_at+28*Payroll.DAY
	game.advance_time(60*Payroll.DAY)
	var avail := WorkEvents.available(game)
	check(avail.size()==6,"All 6 internship micro-events unlock by week 9")
	var bal_before: int=game.payroll.balance
	var res := WorkEvents.resolve(game,"work_ev_side_gig","take")
	check(res!="" and game.payroll.balance==bal_before+60000,"Side gig micro-event awards 600 yuan")
	# Validate save/restore with WorkEvents active during internship
	var snap_work := SaveGame.snapshot(game)
	check(SaveGame.valid(snap_work,game),"Snapshot with WorkEvents passes strict SaveGame.valid")
	check(SaveGame.restore(game,JSON.parse_string(JSON.stringify(snap_work))),"JSON roundtrip restores WorkEvents")
	check(game.career.facts.get("work_ev_side_gig_take",false),"Restored work_ev_side_gig_take matches")
	# Validate epilogue selection + persistence
	var epi := WorkEvents.choose_epilogue(game,"freelance")
	check(epi.contains("600"),"Epilogue references prior side-gig collaboration")
	var snap_epi := SaveGame.snapshot(game)
	check(SaveGame.valid(snap_epi,game),"Snapshot with epilogue passes strict SaveGame.valid")
	check(SaveGame.restore(game,JSON.parse_string(JSON.stringify(snap_epi))),"JSON roundtrip restores epilogue")
	check(WorkEvents.chosen_epilogue(game)=="freelance","Restored epilogue_path matches")

	# 7. Incremental WalkingGrid region update
	var dirty_pts: Array[Vector3]=[Vector3(0,0,0)]
	game.walking.update_region(game,dirty_pts,3.0)

	game.queue_free()
	await process_frame
	print("DIAGNOSTIC_REMEDIATION_TEST failures=",failures)
	quit(failures)
