extends RefCounted

# The first receipt is the source of both eligibility and the opening brief.
var data := {}
const ROUTES := {"signed":"对照双方签过的清单复核","returned":"退回缺项，由接口组补齐","risks":"列明风险，冻结未核字段"}

static func first(friend: Dictionary, employee: Dictionary) -> Dictionary:
	if friend.get("phase")=="delivered": return friend
	if employee.get("phase")=="delivered": return employee
	return {}

func eligible(game: Node3D) -> bool:
	var receipt := first(game.friend_handover.data,game.handover.data)
	return not receipt.is_empty() and game.payroll.minute/Payroll.DAY>int(receipt.completed_at)/Payroll.DAY

func rushed(game: Node3D) -> bool:
	return game.handover.data.get("kind")=="helped"

func owner(game: Node3D) -> OfficeNPC:
	if not game.friend_handover.data.is_empty(): return game.friend_handover.person()
	return game.npc_for_role("b_friend")

func desk(game: Node3D, target: Node3D) -> bool:
	return target is WorkStation and game.career.employer=="b" and target.stable_id in ["handover",game.office.assigned_desk()] and game.onboarding.account_ready() and not game.office.desk_damaged(target)

func status(game: Node3D) -> String:
	if not eligible(game): return ""
	if data.get("sender","")!="": return "第二单已归档 · "+ROUTES[data.route]+"。负责人已用自己的账号发送，回执见 N 页。"
	if data.has("route"):
		var responsible := owner(game)
		if not game.friend_handover.calm(responsible): return "复核单已备好，负责人暂时无法处理；保留原单，尚未外发。"
		return "复核单已备好，交给"+responsible.title.split(" · ")[0]+"当面确认，由负责人发送。"
	return "跨组接口清单复核 · "+("又收到一份催今晚交的临时包，失败重试项空着负责人。" if rushed(game) else "上次说清了交付边界，接口组这次提前把签过的清单和分工发来了。")

func offer(game: Node3D,target: Node3D,options: Dictionary) -> void:
	if not eligible(game) or not (desk(game,target) or target==owner(game) and game.friend_handover.calm(target)): return
	options.choices.append(["第二单 · 跨组接口清单复核","interface_open"])

func show_case(game: Node3D) -> void:
	var choices := []
	var body := status(game)
	if not data.has("route"):
		if rushed(game):
			body+="\n接口包 R2：库存查询已核，失败重试的负责人和重试上限空缺。对外接口负责人是阿乐。"
			choices=[["按书面流程退回，要求接口组补齐两栏","interface_returned"],["单列未核风险，仅转交已核范围","interface_risks"]]
		else:
			body+="\n签认版 R3：库存查询归数据组，失败重试归接口组（上限三次）。陈工要求按这两项验收，发送账号属于阿乐。"
			choices=[["核对版本、两组签名与重试上限","interface_signed"]]
	elif data.get("sender","")=="":
		body+="\n"+{"signed":"两项与签认版一致，核对人已签收。","returned":"接口组回填：接口组值班人负责重试，上限三次。补件已附。","risks":"附件已标记：重试上限及责任人待核，只确认库存查询。"}[data.route]
		if game.speaker==owner(game): choices.append(["请负责人核对范围，用本人账号发给陈工","interface_confirm"])
	choices.append(["收好回执，先离开","interface_close"])
	game.conversation={"text":body,"choices":choices}

func handle(game: Node3D,action: String) -> void:
	var target: Node3D=game.speaker
	if not eligible(game) or not is_instance_valid(target) or game.in_vehicle() or game.player.hp<=0: return
	if game.player.position.distance_to(target.position)>3.5 or not game.can_see(game.player,target): return
	if not desk(game,target) and not (target==owner(game) and game.friend_handover.calm(target)): return
	if action=="interface_close": game.close_interaction(); return
	var route := action.trim_prefix("interface_")
	if not data.has("route") and route in ROUTES and (route=="signed")!=rushed(game):
		data={"route":route,"reviewed":game.payroll.minute,"sender":""}
	elif action=="interface_confirm" and data.has("route") and data.sender=="" and target==owner(game):
		data.sender=target.stable_id
		data.sent_at=game.payroll.minute
		var receipt: String="跨组接口清单复核："+ROUTES[data.route]+"；"+target.title.split(" · ")[0]+"核对范围后亲自发给陈工，留下 R 系列回执。"
		game.career.record("b_interface_receipt",receipt)
		game.recruitment.send("b","b_interface_receipt",receipt)
	show_case(game)
	game.queue_save()

static func valid(value: Variant,world: Dictionary) -> bool:
	if not value is Dictionary: return false
	if world.career.facts.has("b_interface_receipt") and not is_same(world.career.facts.b_interface_receipt,true): return false
	var done: bool=world.career.facts.get("b_interface_receipt",false)
	if value.is_empty(): return not done
	var receipt := first(world.friend_handover,world.work_handover)
	if receipt.is_empty() or not value.get("route") in ROUTES: return false
	if (value.route=="signed")==(receipt.get("kind")=="helped"): return false
	if not CityPopulation.number(value.get("reviewed"),(int(receipt.completed_at)/Payroll.DAY+1)*Payroll.DAY,world.payroll.minute,true): return false
	if value.get("sender")=="": return not done and not value.has("sent_at")
	var id: Variant=value.get("sender")
	return done and world.npcs.has(id) and world.npcs[id].role_id=="b_friend" and (not receipt.has("person") or id==receipt.person) and CityPopulation.number(value.get("sent_at"),value.reviewed,world.payroll.minute,true)
