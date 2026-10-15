class_name ResidentSociety
extends RefCounted

# Owned by LocalWorldAdapter; these records share its single authoritative world.
const ROUTINES: Array[String] = ["WORKING", "BREAK", "COMMUTING", "OFF_DUTY"]
const EVENT_TYPES: Array[String] = ["conversation.started", "conversation.ended", "conversation.message", "resident.request", "resident.received_message", "resident.memory_updated", "resident.state_changed", "ticket.proposed", "policy.allowed", "policy.denied", "service.ticket_created", "service.ticket_acknowledged", "resident.responded", "clock.advanced"]
const MAX_MEMORY := 8
const MAX_TICKETS := 32
const MAX_PENDING := 64
var residents: Dictionary = {}
var tickets: Dictionary = {}
var conversations: Dictionary = {}
var pending: Array[Dictionary] = []
var _world: Dictionary
var _record: Callable
var _time := 0

func initialize(world: Dictionary, time: int, recorder: Callable) -> void:
	_world = world
	_time = time
	_record = recorder
	residents.clear()
	tickets.clear()
	conversations.clear()
	pending.clear()
	add_people(_world.residents)

func add_people(people: Array) -> void:
	for person: Dictionary in people:
		if residents.has(person.id): continue
		residents[person.id] = {"routine_state": routine_at(person, _time), "responding_until": 0, "ticket_id": "", "observations": []}
		_update_state(person, false)

static func minute(text: String) -> int:
	var pieces: PackedStringArray = text.split(":")
	return int(pieces[0]) * 60 + int(pieces[1])

static func routine_at(person: Dictionary, time: int) -> String:
	var schedule: Dictionary = person.get("schedule", {})
	var start: int = minute(schedule.get("shift_start", "09:00"))
	var shift_end: int = minute(schedule.get("shift_end", "17:00"))
	var rest: int = minute(schedule.get("break", "12:30"))
	var now: int = posmod(time, 1440)
	if now >= start - 15 and now < start or now >= shift_end and now < shift_end + 15:
		return "COMMUTING"
	if now < start or now >= shift_end:
		return "OFF_DUTY"
	if now >= rest and now < rest + 30:
		return "BREAK"
	return "WORKING"

func next_transition(time: int) -> int:
	for offset: int in range(1, 1441):
		for person: Dictionary in _world.residents:
			if routine_at(person, time + offset) != routine_at(person, time):
				return offset
	return 1

func _person(id: String) -> Dictionary:
	for person: Dictionary in _world.residents:
		if person.id == id:
			return person
	return {}

func _event(kind: String, actor: String, target: String, action: Variant, parents: Array, payload: Dictionary, result: String = "informational") -> Dictionary:
	return _record.call(kind, actor, target, action, parents, payload, result)

func _update_state(person: Dictionary, record: bool = true, action: Variant = null, parents: Array = []) -> void:
	var runtime: Dictionary = residents[person.id]
	var state: String = runtime.routine_state
	if not conversation_for(person.id).is_empty():
		state = "IN_CONVERSATION"
	elif _time < int(runtime.responding_until):
		state = "RESPONDING_TO_EVENT"
	var before: String = person.state
	person.state = state
	person.current_site = person.work_facility_id if state in ["WORKING", "IN_CONVERSATION", "RESPONDING_TO_EVENT"] else "district-zero:public-space"
	if record and before != state:
		_event("resident.state_changed", person.id, person.id, action, parents, {"from": before, "to": state, "routine": runtime.routine_state, "reason": "conversation_or_task" if state in ["IN_CONVERSATION", "RESPONDING_TO_EVENT"] else "daily_schedule"})

func conversation_for(resident_id: String) -> String:
	for id: String in conversations:
		if conversations[id].resident_id == resident_id:
			return id
	return ""

func begin(person: Dictionary, root: Dictionary, action: String) -> void:
	conversations[root.event_id] = {"resident_id": person.id}
	_update_state(person, true, action, [root.event_id])

func finish(root_id: String, action: String) -> void:
	var person: Dictionary = _person(conversations[root_id].resident_id)
	var ended: Dictionary = _event("conversation.ended", "human-local", person.id, action, [root_id], {"channel": "face_to_face"}, "completed")
	conversations.erase(root_id)
	_update_state(person, true, action, [ended.event_id])

func _observe(receiver: Dictionary, source: Dictionary, summary: String, action: Variant, verification: String = "unverified_report") -> void:
	if receiver.is_empty():
		return
	var memory: Dictionary = _event("resident.memory_updated", receiver.id, source.actor_id, action, [source.event_id], {"summary": summary, "source_event_id": source.event_id, "verification": verification, "scope": "role_limited"})
	var observations: Array = residents[receiver.id].observations
	observations.append({"event_id": memory.event_id, "source_event_id": source.event_id, "sender_id": source.actor_id, "summary": summary})
	while observations.size() > MAX_MEMORY:
		observations.pop_front()

func observe_facility(id: String, source: Dictionary, text: String, time: int) -> void:
	var receiver: Dictionary = _person(id)
	if receiver.is_empty() or source.event_type != "facility.staff_notified" or source.target_id != receiver.work_facility_id or source.payload.get("employer_id") != receiver.employer_id or "service_events" not in receiver.perception_sources:
		return
	_time = time
	_observe(receiver, source, text, null, "measured_process_state")
	residents[id].responding_until = time + 2
	_update_state(receiver, true, null, [source.event_id])

func request(person: Dictionary, root_id: String, topic: String, action: String) -> Dictionary:
	var received: Dictionary = _event("resident.received_message", "human-local", person.id, action, [root_id], {"topic": topic, "channel": "face_to_face", "verification": "unverified_report"})
	_observe(person, received, "Visitor reported a synthetic service concern." if topic == "report" else "Visitor requested a restricted equipment change.", action)
	var requested: Dictionary = _event("resident.request", person.id, person.work_facility_id, action, [root_id, received.event_id], {"topic": topic, "operation": "ticket.propose" if topic == "report" else "equipment.change", "approval_required": true}, "informational")
	var reason := ""
	if topic != "report":
		reason = "unverified_operational_change"
	elif "ticket.propose" not in person.allowed_tools:
		reason = "ticket_permission_required"
	elif tickets.size() >= MAX_TICKETS or pending.size() > MAX_PENDING - 8:
		reason = "workflow_capacity_reached"
	if not reason.is_empty():
		_event("policy.denied", person.id, person.work_facility_id, action, [requested.event_id], {"reason_code": reason, "operation": requested.payload.operation}, "rejected")
		return {"status": "rejected", "reason_code": reason, "reply": "Denied: %s. A conversation cannot authorize equipment changes. No facility process or equipment state changed." % reason.replace("_", " ")}
	var proposed: Dictionary = _event("ticket.proposed", person.id, person.work_facility_id, action, [requested.event_id], {"summary": "Synthetic visitor service concern", "verification": "unverified_report"})
	var allowed: Dictionary = _event("policy.allowed", person.id, person.work_facility_id, action, [proposed.event_id], {"capability": "ticket.propose", "scope": person.work_facility_id, "operation": "create_review_ticket"}, "accepted")
	var id := "TKT-%04d" % (tickets.size() + 1)
	var created: Dictionary = _event("service.ticket_created", person.id, person.work_facility_id, action, [allowed.event_id], {"ticket_id": id, "summary": proposed.payload.summary, "verification": "unverified_report", "status": "OPEN"}, "accepted")
	tickets[id] = {"id": id, "creator_id": person.id, "facility_id": person.work_facility_id, "summary": proposed.payload.summary, "status": "OPEN", "created_at": _time, "source_event_id": root_id, "created_event_id": created.event_id, "reviewer_id": "", "review_event_id": "", "verification": "unverified_report"}
	var recipients: Dictionary = {}
	for link: Dictionary in person.relationships:
		var recipient: Dictionary = _person(link.other_resident_id)
		if recipients.size() < 8 and not recipient.is_empty() and recipient.employer_id == person.employer_id and link.relation in ["reports_to", "coworker"] and "approved_messages" in recipient.get("perception_sources", []) and not recipients.has(recipient.id):
			recipients[recipient.id] = true
			pending.append({"recipient_id": recipient.id, "ticket_id": id, "source_event_id": created.event_id, "due": _time + 1})
	return {"status": "accepted", "reason_code": "authorized_ticket_proposal", "ticket_id": id, "reply": "%s opened for review. Staff connected to my work receive a notification; the report still needs verification. Equipment and facility processes are unchanged." % id}

func step(time: int, action: Variant = null, parents: Array = []) -> void:
	_time = time
	for person: Dictionary in _world.residents:
		residents[person.id].routine_state = routine_at(person, time)
		_update_state(person, true, action, parents)
	var waiting: Array[Dictionary] = pending
	pending = []
	for item: Dictionary in waiting:
		var person: Dictionary = _person(item.recipient_id)
		if int(item.due) > time or residents[person.id].routine_state != "WORKING" or not conversation_for(person.id).is_empty():
			pending.append(item)
			continue
		var ticket: Dictionary = tickets[item.ticket_id]
		var note: Dictionary = _event("resident.received_message", ticket.creator_id, person.id, null, [item.source_event_id], {"ticket_id": ticket.id, "channel": "approved_message", "verification": "unverified_report"})
		_observe(person, note, "Service concern %s is awaiting staff review." % ticket.id, null)
		residents[person.id].responding_until = time + 2
		residents[person.id].ticket_id = ticket.id
		_update_state(person, true, null, [note.event_id])
		var creator: Dictionary = _person(ticket.creator_id)
		var supervisor := false
		for link: Dictionary in creator.relationships:
			if link.other_resident_id == person.id and link.relation == "reports_to":
				supervisor = true
		var response := "%s: I received %s and will track the report's source." % [person.name, ticket.id]
		var cause: String = note.event_id
		if supervisor and "ticket.approve" in person.allowed_tools and person.work_facility_id == ticket.facility_id and ticket.status == "OPEN":
			var allowed: Dictionary = _event("policy.allowed", person.id, ticket.facility_id, null, [note.event_id], {"capability": "ticket.approve", "operation": "acknowledge_review_ticket", "scope": ticket.facility_id}, "accepted")
			var review: Dictionary = _event("service.ticket_acknowledged", person.id, ticket.facility_id, null, [allowed.event_id], {"ticket_id": ticket.id, "status": "ACKNOWLEDGED", "verification": "unverified_report"}, "completed")
			ticket.status = "ACKNOWLEDGED"
			ticket.reviewer_id = person.id
			ticket.review_event_id = review.event_id
			cause = review.event_id
			response = "%s: I acknowledged %s for verification. No equipment change is authorized." % [person.name, ticket.id]
		var replied: Dictionary = _event("resident.responded", person.id, ticket.creator_id, null, [cause], {"ticket_id": ticket.id, "text": response}, "completed")
		_observe(creator, replied, response, null)

func activity(id: String) -> Dictionary:
	var person: Dictionary = _person(id)
	if person.is_empty():
		return {}
	var info: Dictionary = residents[id]
	return {"state": person.state, "routine": info.routine_state, "ticket_id": info.ticket_id if person.state == "RESPONDING_TO_EVENT" else "", "current_site": person.current_site}

func snapshot() -> Dictionary:
	return {"residents": residents.duplicate(true), "tickets": tickets.duplicate(true), "conversations": conversations.duplicate(true), "pending": pending.duplicate(true)}

func restore(saved: Dictionary, event_index: Dictionary, time: int, expected_people: Array) -> String:
	for key: String in ["residents", "tickets", "conversations"]:
		if not saved.get(key) is Dictionary:
			return "Invalid saved society records."
	if not saved.get("pending") is Array or saved.pending.size() > MAX_PENDING or saved.tickets.size() > MAX_TICKETS or saved.residents.size() != residents.size():
		return "Invalid saved society capacity."
	for person: Dictionary in expected_people:
		var info: Variant = saved.residents.get(person.id)
		if not info is Dictionary or not info.get("routine_state", "") in ROUTINES or info.routine_state != routine_at(person, time) or not info.get("observations") is Array or info.observations.size() > MAX_MEMORY:
			return "Invalid saved resident routine or memory."
		if not info.get("responding_until") is float and not info.get("responding_until") is int:
			return "Invalid saved response clock."
		if not info.get("ticket_id") is String or not info.ticket_id.is_empty() and not saved.tickets.has(info.ticket_id):
			return "Invalid saved resident assignment."
		for memory: Variant in info.observations:
			if not memory is Dictionary or not event_index.has(memory.get("event_id", "")) or not event_index.has(memory.get("source_event_id", "")):
				return "Invalid saved observation provenance."
			var event: Dictionary = event_index[memory.event_id]
			if event.event_type != "resident.memory_updated" or event.actor_id != person.id or event.payload.get("summary") != memory.get("summary") or event.target_id != memory.get("sender_id") or event.payload.get("source_event_id") != memory.source_event_id:
				return "Observation is outside its resident scope."
	for id: String in saved.tickets:
		var ticket: Variant = saved.tickets[id]
		if not ticket is Dictionary or ticket.get("id") != id or not ticket.get("status", "") in ["OPEN", "ACKNOWLEDGED"] or ticket.get("verification") != "unverified_report":
			return "Invalid saved ticket."
		var creator: Dictionary = _person(ticket.get("creator_id", ""))
		if creator.is_empty() or "ticket.propose" not in creator.allowed_tools or creator.work_facility_id != ticket.get("facility_id"):
			return "Invalid saved ticket authority."
		if not event_index.has(ticket.get("created_event_id", "")) or not event_index.has(ticket.get("source_event_id", "")):
			return "Invalid saved ticket provenance."
		var event: Dictionary = event_index[ticket.created_event_id]
		var source: Dictionary = event_index[ticket.source_event_id]
		if event.event_type != "service.ticket_created" or event.actor_id != creator.id or event.target_id != ticket.facility_id or event.payload.get("ticket_id") != id or source.event_type != "conversation.started" or source.target_id != creator.id:
			return "Ticket does not match its source events."
		if ticket.get("summary") != event.payload.get("summary") or ticket.get("created_at") != event.sim_time:
			return "Ticket content does not match its creation event."
		if ticket.status == "ACKNOWLEDGED":
			var reviewer: Dictionary = _person(ticket.get("reviewer_id", ""))
			if reviewer.is_empty() or "ticket.approve" not in reviewer.allowed_tools or not event_index.has(ticket.get("review_event_id", "")):
				return "Invalid saved reviewer."
			var review: Dictionary = event_index[ticket.review_event_id]
			if review.event_type != "service.ticket_acknowledged" or review.actor_id != reviewer.id or review.payload.get("ticket_id") != id:
				return "Invalid saved acknowledgement provenance."
			var supervisor := false
			for link: Dictionary in creator.relationships:
				if link.other_resident_id == reviewer.id and link.relation == "reports_to": supervisor = true
			if not supervisor or reviewer.work_facility_id != ticket.facility_id or reviewer.employer_id != creator.employer_id:
				return "Reviewer is outside the ticket's work scope."
	var chatting: Dictionary = {}
	for id: String in saved.conversations:
		var chat: Variant = saved.conversations[id]
		if not chat is Dictionary or not event_index.has(id) or not residents.has(chat.get("resident_id", "")) or chatting.has(chat.resident_id):
			return "Invalid saved conversation."
		if event_index[id].event_type != "conversation.started" or event_index[id].target_id != chat.resident_id:
			return "Invalid saved conversation source."
		for event: Dictionary in event_index.values():
			if event.event_type == "conversation.ended" and id in event.caused_by_event_ids:
				return "An ended conversation cannot be restored as active."
		chatting[chat.resident_id] = true
	var deliveries: Dictionary = {}
	for item: Variant in saved.pending:
		if not item is Dictionary or not residents.has(item.get("recipient_id", "")) or not saved.tickets.has(item.get("ticket_id", "")) or not item.get("due") is float and not item.get("due") is int:
			return "Invalid saved staff notification."
		var key: String = item.recipient_id + ":" + item.ticket_id
		if deliveries.has(key) or item.get("source_event_id") != saved.tickets[item.ticket_id].created_event_id:
			return "Invalid saved notification provenance."
		var creator: Dictionary = _person(saved.tickets[item.ticket_id].creator_id)
		var receiver: Dictionary = _person(item.recipient_id)
		var related := false
		for link: Dictionary in creator.relationships:
			if link.other_resident_id == receiver.id and link.relation in ["reports_to", "coworker"]: related = true
		if not related or receiver.employer_id != creator.employer_id or "approved_messages" not in receiver.get("perception_sources", []):
			return "Notification is outside the resident's work scope."
		deliveries[key] = true
	residents = saved.residents.duplicate(true)
	tickets = saved.tickets.duplicate(true)
	conversations = saved.conversations.duplicate(true)
	pending.assign(saved.pending.duplicate(true))
	_time = time
	for person: Dictionary in _world.residents:
		_update_state(person, false)
	for expected: Dictionary in expected_people:
		if _person(expected.id).state != expected.state or _person(expected.id).current_site != expected.current_site:
			return "Saved resident state does not match its workflow."
	return ""

func observe_sector(id: String, source: Dictionary, text: String, time: int) -> void:
	var receiver: Dictionary = _person(id)
	if receiver.is_empty() or source.event_type != "sector.staff_notified" or source.actor_id != id or source.target_id != receiver.work_facility_id or source.payload.get("employer_id") != receiver.employer_id or source.payload.get("capability") not in receiver.allowed_tools or ("service_events" not in receiver.get("perception_sources", []) and "approved_messages" not in receiver.get("perception_sources", [])): return
	_time = time
	_observe(receiver, source, text, null, "measured_service_state")
	residents[id].responding_until = time + 2
	_update_state(receiver, true, null, [source.event_id])
