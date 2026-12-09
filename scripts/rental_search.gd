class_name RentalSearch
extends Node3D

const MONTH := 30*Payroll.DAY
const TALENT_RENT := 280000
const OFFERS := [
	{"id":"old_lane","name":"榕树街 · 低价招租","at":Vector3(-58,0,45),"advertised":1800,"rent":4500,"deposit":3,"prepay":1,"walk":18,"detail":"中介：1800是床位的价格，照片里这一间4500。窗户朝走廊也算有窗。押三付一，服务费另算。\n你问能不能看合同，对方先问能不能今天转定金；最后说照片这套刚被订走了。","available":false},
	{"id":"river","name":"园区人才公寓 · 海风候补处","at":Vector3(24,0,116),"advertised":2800,"rent":4800,"deposit":3,"prepay":1,"walk":35,"detail":"管家：这里是海风步道登记处，房间在园区东街。普通房月租4800，押三付一，暂时无房。免费候补满30天后，凭在职或实习资格可签园区配租房，月租2800，押一付一。","available":false},
	{"id":"east","name":"东里101 · 现房直租","at":Vector3(58,0,42),"advertised":4200,"rent":4200,"deposit":3,"prepay":1,"walk":22,"detail":"房东：房子可以进去看，合同也能先看。4200一个月，押三付一，入住先付16800。\n你问应届生能否少押一点。他翻了一下手机：押一也行，月租4600。灵活的不是房租，是付款方式。","available":true}
]
var game: Node3D
var points: Array[RentalPoint]=[]
var notice := ""

static func blank(enabled: bool=false) -> Dictionary:
	return {"enabled":enabled,"started":false,"viewed":[],"guide":"","lease":"","rent":0,"deposit":0,"next_due":0,"arrears":0,"paid":0}

func state() -> Dictionary:
	if not game.story.data.has("rental"): game.story.data.rental=blank()
	return game.story.data.rental

func _ready() -> void:
	var hosts := [
		{"outfit":"office","variation":101,"role":"中介"},
		{"outfit":"office_female","variation":102,"role":"公寓管家"},
		{"outfit":"casual","variation":103,"role":"房东"}
	]
	for i in range(OFFERS.size()):
		var offer: Dictionary=OFFERS[i]
		var point := RentalPoint.new();point.stable_id="rental_"+offer.id;point.title=offer.name;point.position=offer.at
		add_child(point);points.append(point)
		Shapes.box(point,Vector3(.85,1.2,.08),Vector3(-.65,1.2,0),Color("45605b"))
		var label := Shapes.label(point,"招租 / E\n"+str(offer.advertised)+"元起",Vector3(-.65,1.3,.06),26)
		label.pixel_size=.003
		var host := HumanVisual.new()
		host.outfit=hosts[i].outfit
		host.variation=hosts[i].variation
		host.position=Vector3(.55,0,0)
		point.add_child(host)
		var tag := Shapes.label(point,hosts[i].role,Vector3(.55,2.08,0),22)
		tag.pixel_size=.0026
		point.hide()

func sync() -> void:
	for point in points: point.visible=state().started and not game.story.campus()

func begin() -> void:
	var data := state()
	if not data.enabled or data.started: return
	data.started=true;game.payroll.balance+=1800000
	game.career.record("rental_savings","带着18000元搬家储蓄进入秋招。看房首付款会占用这些钱，押金不等于可用余额。")
	sync();game.queue_save()

func required() -> bool:
	return state().enabled and state().started and state().lease==""

func target() -> RentalPoint:
	for point in points:
		if point.stable_id==state().guide: return point
	return null

func clear_guide() -> void:
	state().guide=""

func open(point: RentalPoint) -> void:
	if not point in points or not state().started: return
	clear_guide()
	var index := points.find(point)
	var offer: Dictionary=OFFERS[index]
	if not offer.id in state().viewed:
		state().viewed.append(offer.id)
		game.advance_time(45)
	game.speaker=point
	game.conversation={"text":offer.name+"\n"+offer.detail,"choices":[["记下真实条件，打开对比","rental_compare"],["先离开，再想想","rental_leave"]]}
	if offer.id=="river":
		game.conversation.text+="\n"+talent_status()
		if can_register(): game.conversation.choices.append(["免费登记候补","rental_register"])
		elif can_move(): game.conversation.choices.append(["查看退押与换房账单","rental_compare"])
	game.queue_save()

func handle(action: String) -> bool:
	if action=="rental_register":
		register_talent()
		game.panels.show_page("rental")
		return true
	if action=="rental_compare": game.panels.show_page("rental");return true
	if action=="rental_leave": game.close_interaction();return true
	return false

func guide(id: String) -> void:
	game.story.response.clear_guide();game.city_life.walk.guiding=false
	if game.social.outing.has("guiding"): game.social.outing.guiding=false
	state().guide="rental_"+id
	game.home.guiding=false;game.transit.waypoint="";game.driving.guide_car="";game.city_life.guide=""
	game.panels.show_page("");game.queue_save()

func sign_lease(low_deposit: bool) -> bool:
	var data := state()
	if not required() or data.viewed.size()<3: notice="先到三处现场核实，再比较合同。";return false
	var rent := 460000 if low_deposit else 420000
	var deposit := rent*(1 if low_deposit else 3)
	if game.payroll.balance<rent+deposit: notice="余额不足以支付这份合同的押金和首月租金，请比较另一种付款方案。";return false
	game.payroll.balance-=rent+deposit
	data.lease="east_flexible" if low_deposit else "east_standard"
	data.rent=rent;data.deposit=deposit;data.paid=rent;data.next_due=game.payroll.minute+MONTH;data.guide=""
	game.career.record("rental_signed","租下东里101：月租%d元，押金%d元。押金冻结，首月租金已付；之后每30天付租。"%[rent/100,deposit/100])
	notice="钥匙到手。家已标在地图上，现在可以自由选择公司参加面试。"
	game.home.guiding=true;game.queue_save();return true

func can_register() -> bool:
	var data := state()
	return data.started and not data.has("queued_at")

func register_talent() -> bool:
	if not can_register(): return false
	state().queued_at=game.payroll.minute
	notice="已免费登记人才公寓候补。"+talent_status()
	game.queue_save()
	return true

func can_move() -> bool:
	var data := state()
	return data.lease in ["east_standard","east_flexible"] and data.has("queued_at") and game.payroll.minute>=data.queued_at+MONTH and game.career.employer!=""

func talent_status() -> String:
	var data := state()
	if data.lease=="talent": return "已入住园区人才公寓 · 月租 ¥2800，冻结押金 ¥2800。"
	if not data.has("queued_at"): return "人才公寓免费候补，登记满30天后可凭在职或实习资格换房。"
	var opens := int(data.queued_at)+MONTH
	if game.payroll.minute<opens:
		return "人才公寓候补已登记 · "+game.recruitment.stamp(opens)+" 起核验资格。"
	if game.career.employer=="": return "候补已满30天，取得在职或实习资格后即可办理。"
	return "空房通知 · 园区人才公寓可以入住。原押金 ¥%.2f 退回，结清欠租 ¥%.2f，再付新押金 ¥2800 和首月 ¥2800。旧租约整月计费，已付租金不退。"%[data.deposit/100.0,data.arrears/100.0]

func move_to_talent() -> bool:
	if not can_move(): return false
	var data := state()
	var refund := int(data.deposit)
	var due := int(data.arrears)
	if game.payroll.balance+refund<due+2*TALENT_RENT:
		notice="退押后仍差 ¥%.2f，原租约继续。"%((due+2*TALENT_RENT-refund-game.payroll.balance)/100.0)
		return false
	var was_home: bool=game.home.inside(game.player.position)
	if was_home and not game.player.stand_up(): return false
	game.payroll.balance+=refund-due-2*TALENT_RENT
	data.paid+=due+TALENT_RENT
	data.merge({"lease":"talent","moved_at":game.payroll.minute,"rent":TALENT_RENT,"deposit":TALENT_RENT,"arrears":0,"next_due":game.payroll.minute+MONTH,"guide":""},true)
	game.home.select_address(true)
	if was_home: game.player.position=game.home.entrance.position
	game.home.guiding=true
	notice="已搬到园区人才公寓。退回东里押金 ¥%.2f，结清欠租 ¥%.2f，新押金与首月租金各 ¥2800。"%[refund/100.0,due/100.0]
	game.career.record("rental_talent_move",notice)
	game.say(notice)
	game.queue_save()
	return true

func tick() -> void:
	var data := state()
	if data.lease=="": return
	if game.payroll.minute>=data.next_due:
		var months := 1+int((game.payroll.minute-data.next_due)/MONTH)
		data.arrears+=months*data.rent;data.next_due+=months*MONTH
		game.say("房租到期：%d元。可在 J 的租房记录查看余额与欠租。"%(months*data.rent/100))
		game.queue_save()
	var pay := mini(game.payroll.balance,data.arrears)
	if pay>0:
		game.payroll.balance-=pay;data.arrears-=pay;data.paid+=pay;game.queue_save()

func page(view: GamePageView) -> void:
	var data := state()
	var summary := view.make_card(null,true)
	view.card_label(summary,("我的住址 · "+game.home.room.address+" · 每月 ¥%.2f"%(data.rent/100.0)) if data.lease!="" else "秋招第一件事：先有个能睡觉的地方。每次到场核实花45分钟；广告价格不等于签约价。",view.ACCENT,16)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation",16)
	summary.add_child(stats)
	for metric in [
		["可用余额","¥%.0f"%(game.payroll.balance/100.0),Color("7ad19a") if game.payroll.balance>=920000 else Color("e88a6d")],
		["冻结押金","¥%.0f"%(data.deposit/100.0),view.ACCENT],
		["累计已付","¥%.0f"%(data.paid/100.0),Color("dce8ee")],
		["当前欠租","¥%.0f"%(data.arrears/100.0),Color("e88a6d") if data.arrears>0 else view.MUTED]
	]:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		stats.add_child(cell)
		view.card_label(cell,metric[0],view.MUTED,13)
		view.card_label(cell,metric[1],metric[2],20)
	var ratio_bar := ProgressBar.new()
	ratio_bar.min_value=0; ratio_bar.max_value=100; ratio_bar.value=data.rent/8640.0 if data.rent>0 else 51.0
	ratio_bar.show_percentage=false; ratio_bar.custom_minimum_size.y=10
	summary.add_child(ratio_bar)
	view.card_label(summary,("按连续受雇30天实习收入 ¥8640 估算，本月房租占 %.0f%%。"%ratio_bar.value) if data.rent>0 else "连续受雇30天的实习收入估算 ¥8640；4200—4600 元房租占 49%%—53%%（未受雇时无收入）。已现场核实：%d / 3"%data.viewed.size(),view.MUTED,14)
	# Three-column side-by-side comparison cards
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",12)
	columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	view.body.add_child(columns)
	for offer in OFFERS:
		var seen: bool=offer.id in data.viewed
		var card := view.make_card(columns,seen and offer.available)
		view.card_label(card,offer.name,view.ACCENT,16)
		var price_line := "海风办事处登记 · 住房位于园区东街" if offer.id=="river" else "广告 ¥%d起 · 步行%d分"%[offer.advertised,offer.walk]
		view.card_label(card,price_line,view.MUTED,13)
		if seen:
			var real_line := "现场 ¥%d/月 · 押%d付%d · 首付 ¥%d"%[offer.rent,offer.deposit,offer.prepay,offer.rent*(offer.deposit+offer.prepay)]
			var status_tag := "可签约现房" if offer.available else "不可直接签约"
			if offer.id=="river":
				real_line="配租 ¥2800/月 · 押一付一 · 首付 ¥5600"
				status_tag="已入住" if data.lease=="talent" else "空房可签" if can_move() else "候补配租"
			view.card_label(card,real_line,Color("7ad19a") if offer.available else Color("e89772"),14)
			view.card_label(card,"["+status_tag+"] "+offer.detail,Color("e3edf2"),13)
		else:
			view.card_label(card,"尚未现场核实。\n广告价与真实条件可能存在差异。",view.MUTED,14)
		view.action_in(card,"rental-"+offer.id,"再核对一次" if seen else "前往现场核实",func(): guide(offer.id))
		if offer.id=="river":
			view.card_label(card,talent_status(),view.ACCENT,14)
			if can_register(): view.action_in(card,"talent-register","免费登记候补",func(): register_talent();view.refresh())
			elif can_move(): view.action_in(card,"talent-move","退旧押金并签约入住",func(): move_to_talent();view.refresh())
	if required():
		var sign_row := HBoxContainer.new()
		sign_row.add_theme_constant_override("separation",12)
		view.body.add_child(sign_row)
		view.action_in(sign_row,"lease-standard","签东里101 · 押三付一 · 首付16800 / 月租4200",func(): sign_lease(false);view.refresh(),data.viewed.size()<3)
		view.action_in(sign_row,"lease-flexible","签东里101 · 押一付一 · 首付9200 / 月租4600",func(): sign_lease(true);view.refresh(),data.viewed.size()<3)
	elif data.lease!="":
		view.paragraph("已签约 · 下次付租："+game.recruitment.stamp(data.next_due)+"。工资到账时会先补欠租；未付部分记为欠租，暂不收回住处。",view.ACCENT)
	if notice!="": view.paragraph(notice,view.ACCENT)

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("enabled") is bool or not data.get("started") is bool or not data.get("viewed") is Array: return false
	var ids := []
	for offer in OFFERS: ids.append(offer.id)
	var seen := []
	for id in data.viewed:
		if not id in ids or id in seen: return false
		seen.append(id)
	if not data.get("guide") in ["","rental_old_lane","rental_river","rental_east"] or not data.get("lease") in ["","east_standard","east_flexible","talent"]: return false
	for key in ["rent","deposit","next_due","arrears","paid"]:
		if not CityPopulation.number(data.get(key),0,1e12,true): return false
	if not data.enabled and data.started or not data.started and (not data.viewed.is_empty() or data.guide!=""): return false
	if data.has("queued_at") and (not data.started or not CityPopulation.number(data.queued_at,0,1e12,true)): return false
	if data.has("moved_at")!=(data.lease=="talent"): return false
	if data.lease=="talent":
		if not data.has("queued_at") or not CityPopulation.number(data.moved_at,int(data.queued_at)+MONTH,1e12,true): return false
		return data.enabled and data.started and data.viewed.size()==3 and data.rent==TALENT_RENT and data.deposit==TALENT_RENT and data.next_due>=data.moved_at+MONTH and int(data.next_due-data.moved_at)%MONTH==0 and data.paid>=TALENT_RENT+420000
	if data.lease=="": return data.rent==0 and data.deposit==0 and data.next_due==0 and data.arrears==0 and data.paid==0
	var rent := 420000 if data.lease=="east_standard" else 460000
	return data.enabled and data.started and data.viewed.size()==3 and data.rent==rent and data.deposit==rent*(3 if data.lease=="east_standard" else 1) and data.next_due>0 and data.paid>=rent
