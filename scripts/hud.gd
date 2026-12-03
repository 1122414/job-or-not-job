class_name StreetHUD
extends Control

var game: Node3D
var font: Font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
var toast := ""
var toast_time := 0.0
var chat_row: HBoxContainer
var chat_input: LineEdit
var chat_send: Button
var chat_cancel: Button
var chat_reply: RichTextLabel
var chat_choices: Array[Button]=[]
var chat_context := {}
var _panel_style: StyleBoxFlat
var _dialogue_style: StyleBoxFlat
var _pill_style: StyleBoxFlat
var _accent_pill_style: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_init_styles()
	chat_row=HBoxContainer.new();chat_row.add_theme_constant_override("separation",8)
	chat_row.add_theme_font_override("font",font)
	chat_row.add_theme_font_size_override("font_size",17)
	add_child(chat_row)
	chat_input=LineEdit.new();chat_input.name="FreeChatInput"
	chat_input.placeholder_text="自己说点什么……";chat_input.max_length=500
	chat_input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	chat_input.focus_entered.connect(func(): game.free_chat.hold_input())
	chat_input.text_changed.connect(func(value: String): game.free_chat.draft=value)
	chat_input.text_submitted.connect(func(_value: String): send_chat())
	chat_row.add_child(chat_input)
	chat_send=Button.new();chat_send.text="发送";chat_send.custom_minimum_size.x=72
	chat_send.pressed.connect(send_chat);chat_row.add_child(chat_send)
	chat_cancel=Button.new();chat_cancel.text="取消"
	chat_cancel.pressed.connect(func(): game.free_chat.cancel();game.free_chat.notice="已取消本次回复。";sync_chat())
	chat_row.add_child(chat_cancel)
	chat_reply=RichTextLabel.new();chat_reply.bbcode_enabled=false
	chat_reply.add_theme_font_override("normal_font",font)
	chat_reply.add_theme_font_size_override("normal_font_size",18)
	add_child(chat_reply)
	chat_row.hide();chat_reply.hide()

func _init_styles() -> void:
	_panel_style=StyleBoxFlat.new()
	_panel_style.bg_color=Color(0.055,0.085,0.11,0.90)
	_panel_style.border_color=Color(0.28,0.40,0.47,0.58)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(8)
	_dialogue_style=StyleBoxFlat.new()
	_dialogue_style.bg_color=Color(0.035,0.055,0.075,0.84)
	_dialogue_style.border_color=Color(0.65,0.70,0.72,0.28)
	_dialogue_style.set_border_width_all(1)
	_dialogue_style.set_corner_radius_all(8)
	_pill_style=StyleBoxFlat.new()
	_pill_style.bg_color=Color(0.04,0.065,0.085,0.76)
	_pill_style.border_color=Color(0.32,0.43,0.50,0.40)
	_pill_style.set_border_width_all(1)
	_pill_style.set_corner_radius_all(6)
	_accent_pill_style=StyleBoxFlat.new()
	_accent_pill_style.bg_color=Color(0.08,0.11,0.14,0.88)
	_accent_pill_style.border_color=Color(0.89,0.75,0.44,0.65)
	_accent_pill_style.set_border_width_all(1)
	_accent_pill_style.set_corner_radius_all(6)

func send_chat() -> void:
	game.free_chat.send(chat_input.text)
	sync_chat()

func sync_chat() -> void:
	var active: bool=game.free_chat.inline_available()
	chat_row.visible=active
	chat_reply.visible=active and game.free_chat.reply_text!=""
	if not active:
		if is_instance_valid(game.free_chat.actor): game.free_chat.close()
		for button in chat_choices: button.hide()
		chat_context={}
		return
	game.free_chat.attach(game.speaker)
	var chat: FreeChat=game.free_chat
	if chat_input.text!=chat.draft: chat_input.text=chat.draft
	chat_input.editable=not chat.pending;chat_send.disabled=chat.pending
	chat_cancel.visible=chat.pending
	chat_reply.visible=chat.reply_text!=""
	if chat_reply.text!=chat.reply_text:
		chat_reply.text=chat.reply_text;chat_reply.scroll_to_line(0)
	if chat_context!=game.conversation:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		for button in chat_choices: button.queue_free()
		chat_choices.clear();chat_context=game.conversation.duplicate(true)
		for i in range(game.conversation.choices.size()):
			var button := Button.new()
			button.text=str(i+1)+"  "+game.conversation.choices[i][0]
			button.alignment=HORIZONTAL_ALIGNMENT_LEFT;button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			button.add_theme_font_override("font",preload("res://assets/fonts/NotoSansCJKsc-Regular.otf"))
			button.add_theme_font_size_override("font_size",17)
			button.add_theme_color_override("font_color",Color("f5d386"))
			button.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
			button.pressed.connect(func(): game.choose(i))
			add_child(button);chat_choices.append(button)


func text_at(pos: Vector2, text: String, size: int = 20, color: Color = Color.WHITE) -> void:
	draw_string_outline(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,1,Color(0,0,0,0.6))
	draw_string(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _process(delta: float) -> void:
	if not get_tree().paused: toast_time = maxf(0,toast_time-delta)
	sync_chat()
	queue_redraw()

func _draw() -> void:
	if not game.player: return
	var p: OfficePlayer = game.player
	var w := size.x
	var h := size.y
	var scene_dialogue: bool=game.conversation.get("scene",false)
	var center := Vector2(112,h-138)
	draw_circle(center,84,Color(0.04,0.065,0.085,0.92))
	draw_circle(center,78,Color("263943"))
	# Coastal sea strip on the northern edge of the circular minimap
	var map_scale := 0.5
	var map_origin := Vector2(0,54)
	var sea_y := center.y+(114-map_origin.y)*map_scale
	if sea_y<center.y+76:
		var sea_pts := PackedVector2Array()
		for i in range(25):
			var ang := lerpf(0.28,PI-0.28,float(i)/24.0)
			var pt := center+Vector2(cos(ang),sin(ang))*76
			if pt.y>=sea_y: sea_pts.append(pt)
		if sea_pts.size()>=3: draw_colored_polygon(sea_pts,Color("1e4f68"))
	# District blocks & central park greens
	for block in [[Vector2(-46,42),Vector2(28,24),Color("354850")],[Vector2(46,42),Vector2(28,24),Color("354850")],[Vector2(0,58),Vector2(38,22),Color("33554b")],[Vector2(38,56),Vector2(18,14),Color("365b4c")]]:
		var bp: Vector2=center+(block[0]-map_origin)*map_scale
		var bs: Vector2=block[1]*map_scale
		draw_rect(Rect2(bp-bs*0.5,bs),block[2])
	var route := PackedVector2Array()
	for point in game.transit.curve.get_baked_points(): route.append(center+(Vector2(point.x,point.z)-map_origin)*map_scale)
	draw_polyline(route,Color("8ea7a8"),4.5,true)
	for x in [-14,14]:
		var point := center+(Vector2(x,-4)-map_origin)*map_scale
		draw_rect(Rect2(point-Vector2(5.5,4.5),Vector2(11,9)),Color("5f89a3") if x<0 else Color("a8866c"))
	var book_pt := center+(Vector2(CityPopulation.POINTS.bookshop_entry.x,CityPopulation.POINTS.bookshop_entry.z)-map_origin)*map_scale
	draw_rect(Rect2(book_pt-Vector2(3.5,3.5),Vector2(7,7)),Color("e6d7a8"))
	for stop in CityLayout.STOPS:
		draw_circle(center+(Vector2(stop.point.x,stop.point.z)-map_origin)*map_scale,3.2,Color("e8c474"))
	draw_circle(center+(Vector2(game.transit.bus.position.x,game.transit.bus.position.z)-map_origin)*map_scale,3.6,Color("eb8e5b"))
	var destination: Node3D=game.navigation_target()
	if destination:
		var point := center+(Vector2(destination.position.x,destination.position.z)-map_origin)*map_scale
		draw_arc(point,6.5,0,TAU,24,Color("f5d27a"),1.8)
	CityMapView.draw_home(self,center+(Vector2(game.home.entrance.position.x,game.home.entrance.position.z)-map_origin)*map_scale,"家")
	var marker := center+(Vector2(p.position.x,p.position.z)-map_origin)*map_scale
	marker=center+(marker-center).limit_length(70)
	# Subtle player view cone
	var cone := PackedVector2Array([marker])
	for step in range(9):
		var a := -p.yaw-PI*0.5+lerpf(-0.48,0.48,float(step)/8.0)
		cone.append(marker+Vector2(cos(a),sin(a))*22)
	draw_colored_polygon(cone,Color(0.39,0.84,0.94,0.20))
	var points := PackedVector2Array()
	for point in [Vector2(0,-8),Vector2(-5,6),Vector2(0,3),Vector2(5,6)]: points.append(marker+point.rotated(-p.yaw))
	draw_colored_polygon(points,Color("63d6ef"))
	draw_arc(center,79,0,TAU,48,Color(0.42,0.56,0.64,0.65),1.6)
	text_at(center+Vector2(-5,-62),"N",12,Color("f0e6d3"))
	draw_style_box(pill_style(),Rect2(28,h-54,168,42))
	draw_rect(Rect2(36,h-47,152,8),Color("19272b"))
	draw_rect(Rect2(36,h-47,152*float(p.hp)/100,8),Color("5ec47c") if p.protection<=0 else Color("63d6ef"))
	text_at(Vector2(36,h-21),game.location_name(),14,Color("eef3f5"))
	if game.alert_level()>0:
		draw_style_box(accent_pill_style(),Rect2(w-218,16,196,38))
		text_at(Vector2(w-206,43),"★".repeat(game.alert_level())+"☆".repeat(5-game.alert_level()),24,Color("e8c46f"))
	var clock_str: String=game.clock_text()
	var clock_w := font.get_string_size(clock_str,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+24
	var clock_y := 60.0 if game.alert_level()>0 else 18.0
	draw_style_box(pill_style(),Rect2(w-clock_w-22,clock_y,clock_w,30))
	text_at(Vector2(w-clock_w-10,clock_y+21),clock_str,15,Color("e4edf2"))
	if game.save_problem!="":
		draw_style_box(accent_pill_style(),Rect2(w-286,clock_y+36,264,28))
		text_at(Vector2(w-274,clock_y+55),"进度未保存 · F5 重试 / Esc 菜单",13,Color("f0c975"))
	if game.panels.page=="" and not scene_dialogue:
		var goal: String=game.objective_text()
		var lines := wrap_lines(goal,480,16)
		var goal_width := 0.0
		for i in range(mini(2,lines.size())): goal_width=maxf(goal_width,font.get_string_size(lines[i],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)
		var goal_h: float=float(lines.size()*23+14) if lines.size()<2 else 60.0
		if goal_width>0:
			draw_style_box(panel_style(),Rect2(20,16,goal_width+28,goal_h))
			draw_rect(Rect2(20,22,3.5,goal_h-12),Color("e6c785"))
		for i in range(mini(2,lines.size())): text_at(Vector2(34,39+i*23),lines[i],16,Color("f4ecdc"))
		var shortcut_text := "J 安排   M 城区   P 人物   TAB 背包"
		var shortcut_w := font.get_string_size(shortcut_text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+22
		var shortcut_y: float=16.0+goal_h+8.0
		draw_style_box(pill_style(),Rect2(20,shortcut_y,shortcut_w,26))
		text_at(Vector2(31,shortcut_y+18),shortcut_text,13,Color("d5e0e6"))
		if game==get_tree().current_scene and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
			var tip_text := "点击画面控制视角 · Esc 释放鼠标"
			var tip_w := font.get_string_size(tip_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+24
			draw_style_box(accent_pill_style(),Rect2(20,shortcut_y+32,tip_w,28))
			text_at(Vector2(32,shortcut_y+51),tip_text,14,Color("f2d282"))
		if destination:
			var dist_text := "目的地  %dm" % int(p.position.distance_to(destination.position))
			var dist_w := font.get_string_size(dist_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+20
			draw_style_box(accent_pill_style(),Rect2(28,h-84,dist_w,26))
			text_at(Vector2(38,h-66),dist_text,14,Color("f5d386"))
	if not scene_dialogue:
		draw_style_box(pill_style(),Rect2(w-98,h-44,76,28))
		text_at(Vector2(w-86,h-25),"H  帮助",13,Color("d8e3e8"))
	var subtitle_top := h-92.0
	if game.city_life and game.panels.page=="" and game.conversation.is_empty():
		var caption: String=game.city_life.caption()
		if caption=="" and game.commons: caption=game.commons.caption()
		if caption!="":
			var width := minf(780,w-340)
			var subtitle_lines := wrap_lines(caption,width-40,18)
			var height := 32+subtitle_lines.size()*26
			var at := Vector2((w-width)/2,h-height-85)
			subtitle_top=at.y
			draw_style_box(dialogue_style(),Rect2(at,Vector2(width,height)))
			for i in range(subtitle_lines.size()): text_at(at+Vector2(20,26+i*26),subtitle_lines[i],18)
	if game.transit.riding and game.panels.page=="":
		var bus_text: String="101 · "+("已离线停靠 · E 下车 / 接管" if game.transit.bus.taken else "已到站 · E 下车" if game.transit.current_stop>=0 else "E 请求下车 · 下一站 "+str(CityLayout.STOPS[game.transit.next_stop].title))
		var bw := font.get_string_size(bus_text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+32
		draw_style_box(accent_pill_style(),Rect2((w-bw)/2,h-76,bw,36))
		text_at(Vector2((w-bw)/2+16,h-52),bus_text,16,Color("f5d386"))
	if game.driving.in_vehicle() and game.panels.page=="":
		var drive_text := "%02d km/h   W/S 油门与倒车 · A/D 转向 · 空格手刹 · E 下车" % roundi(absf(game.driving.active.speed)*3.6)
		var dw := font.get_string_size(drive_text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+32
		draw_style_box(accent_pill_style(),Rect2((w-dw)/2,h-76,dw,36))
		text_at(Vector2((w-dw)/2+16,h-52),drive_text,15,Color("f5d386"))
	var person: Node3D=game.speaker if is_instance_valid(game.speaker) else game.focus_target
	if game.panels.page=="" and TargetStatus.supported(person) and person.visible:
		var status := TargetStatus.describe(game,person)
		var show_combat: bool=status.hp<100 or status.fear>0 or game.alert_level()>0
		var card_h := 124.0 if show_combat else 92.0
		var at := Vector2(w-340,clock_y+40)
		draw_style_box(panel_style(),Rect2(at,Vector2(318,card_h)))
		text_at(at+Vector2(14,25),status.name+" · "+status.state.left(12),15,Color("f5efe2"))
		var y_off := 44.0
		if show_combat:
			draw_rect(Rect2(at+Vector2(14,38),Vector2(290,8)),Color("33292d"))
			draw_rect(Rect2(at+Vector2(14,38),Vector2(290*status.hp/100.0,8)),Color("e4835e") if status.hp<60 else Color("68c083"))
			text_at(at+Vector2(14,64),"状态 %d / 100"%status.hp,13,Color("d8dfe3"))
			y_off=82.0
		text_at(at+Vector2(14,y_off+8),"好感 %+d   信任 %+d   戒备 %d"%[status.affinity,status.trust,status.fear],14,Color("c7d8e0"))
		text_at(at+Vector2(14,y_off+30),status.reason.left(22),13,Color("e6c785"))
	var target: Node3D = null if game.in_vehicle() else game.focus_target
	if target and game.panels.page=="" and game.conversation.is_empty():
		var verb := "交谈" if target is OfficeNPC or target is CityResident or target is AutumnStoryPoint and target.person else "使用"
		if target is CityCar: verb="乘坐 / 接管" if target.bus_mode else "抢夺车辆" if target.traffic and not target.taken else "驾驶"
		if target is OfficeProp: verb="收进背包" if target.portable() else "查看固定支架" if target.kind in ["panel","side_panel"] else "推掀"
		if target is OfficeNPC and target.dead: verb="查看"
		if target is CityResident and not target.available(): verb="查看"
		var title: String=target.title.split(" · ")[0]
		var hint := "E  "+verb+"  ·  "+title
		if target is OfficeProp and target.damaged: hint+="（已损坏）"
		var width := font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+40
		draw_style_box(panel_style(),Rect2((w-width)/2,h-78,width,42))
		text_at(Vector2((w-width)/2+20,h-51),hint,18)
	if toast_time>0 and game.panels.page=="" and game.conversation.is_empty():
		var width := minf(620,w-300)
		var lines := wrap_lines(toast,width-36,17)
		var height := mini(3,lines.size())*25+24
		var top := minf(h-104,subtitle_top-12)-height
		draw_style_box(panel_style(),Rect2((w-width)/2,top,width,height))
		for i in range(mini(lines.size(),3)): text_at(Vector2((w-width)/2+18,top+29+i*25),lines[i],17,Color("e1e5e6"))
	if p.dead>0:
		draw_rect(Rect2(0,h*0.4,w,100),Color(0.15,0,0,0.75))
		text_at(Vector2(w*0.38,h*0.4+60),"今天，先躺一下。",34,Color("e27670"))

	if not game.conversation.is_empty() and not game.conversation.get("ai_interview",false):
		var in_scene: bool=scene_dialogue
		var panel_x: float=w*0.22
		var panel_width: float=w*(0.64 if in_scene else 0.75)
		var dialogue_lines := wrap_lines(game.conversation.text,panel_width-48,18)
		var option_lines: Array=[]
		var option_height: float=0
		for i in range(game.conversation.choices.size()):
			var lines := wrap_lines(str(i+1)+"  "+game.conversation.choices[i][0],panel_width-48,17)
			option_lines.append(lines)
			option_height+=lines.size()*23+6
		var actor: OfficeNPC=game.npc_for_role(game.conversation.get("actor","")) if in_scene else game.speaker if game.speaker is OfficeNPC else null
		var name_height: float=30 if in_scene and actor else 0
		var inline_chat: bool=chat_row.visible
		var text_height: float=minf(120,maxf(32,wrap_lines(game.free_chat.reply_text,panel_width-48,18).size()*28+4)) if chat_reply.visible else dialogue_lines.size()*25
		var notice_lines := wrap_lines(game.free_chat.notice,panel_width-48,14) if inline_chat else PackedStringArray()
		var notice_height: float=notice_lines.size()*22
		var height: float=95+name_height+text_height+option_height+notice_height if inline_chat else maxf(112,76+name_height+text_height+option_height)
		var top: float=h-52-height
		if actor and not in_scene:
			var npc: OfficeNPC=actor
			draw_style_box(panel_style(),Rect2(panel_x,top-39,panel_width,35))
			text_at(Vector2(panel_x+24,top-16),npc.title+"  ·  "+game.relationship(npc),16)
		draw_style_box(dialogue_style() if in_scene else panel_style(),Rect2(panel_x,top,panel_width,height))
		var y: float=top+30
		if actor and in_scene:
			text_at(Vector2(panel_x+24,y),actor.title.split(" · ")[0],17,Color("e4c889"))
			y+=name_height
		if chat_reply.visible:
			chat_reply.position=Vector2(panel_x+24,y-20);chat_reply.size=Vector2(panel_width-48,text_height)
			y+=text_height
		else:
			for line in dialogue_lines:
				text_at(Vector2(panel_x+24,y),line,18)
				y+=25
		y+=8 if inline_chat else 12
		for i in range(option_lines.size()):
			var lines: PackedStringArray=option_lines[i]
			if inline_chat and i<chat_choices.size():
				chat_choices[i].position=Vector2(panel_x+24,y-19)
				chat_choices[i].size=Vector2(panel_width-48,lines.size()*23+6)
				y+=lines.size()*23+6
			else:
				for line in lines:
					text_at(Vector2(panel_x+24,y),line,17,Color("f5d386"));y+=23
				y+=6
		if inline_chat:
			chat_row.position=Vector2(panel_x+24,y-9)
			chat_row.size=Vector2(panel_width-48,40)
			for i in range(notice_lines.size()): text_at(Vector2(panel_x+24,chat_row.position.y+60+i*22),notice_lines[i],14,Color("e4be70"))
		text_at(Vector2(panel_x+24,top+height-14),"Enter 发送 · Esc 结束输入 · 可点击或用数字键选择" if inline_chat else game.conversation.get("hint","数字键选择 · 走开或动手立即中断"),13,Color("a4b3bd"))

	if game.debug_open:
		text_at(Vector2(270,95),"DEBUG stage=%d employer=%s facts=%d fps=%d" % [game.career.stage,game.career.employer,game.career.facts.size(),Engine.get_frames_per_second()],16)

func panel_style() -> StyleBoxFlat:
	if _panel_style==null: _init_styles()
	return _panel_style

func dialogue_style() -> StyleBoxFlat:
	if _dialogue_style==null: _init_styles()
	return _dialogue_style

func pill_style() -> StyleBoxFlat:
	if _pill_style==null: _init_styles()
	return _pill_style

func accent_pill_style() -> StyleBoxFlat:
	if _accent_pill_style==null: _init_styles()
	return _accent_pill_style

func wrap_lines(value: String,width: float,font_size: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for character in value:
		if character=="\n" or font.get_string_size(line+character,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:
			lines.append(line)
			line="" if character=="\n" else character
		else: line+=character
	if not line.is_empty(): lines.append(line)
	return lines
