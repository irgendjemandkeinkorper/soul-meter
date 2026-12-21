class_name ShopScreen
extends Screen
## Pandora-backed storefront for Dom's vendor economy.

const VendorData := preload("res://globals/vendor_registry.gd")
const VendorIdsData := preload("res://data/generated/vendor_ids.gd")
const TreatmentNoticeScene := preload("res://ui/components/treatment_notice.tscn")
const TreatmentNoticeScript := preload("res://ui/components/treatment_notice.gd")
const LEGACY_SHOPS := {
	"items": VendorIdsData.LOAM_AND_LANTERN,
	"equipment": VendorIdsData.IRON_AND_THREAD,
}

var _vendor_id := VendorIdsData.LOAM_AND_LANTERN
var _catalog: VBoxContainer
var _gp_label: Label
var _status_label: Label
var _treatment_notice: TreatmentNoticeScript
var _barter_label: Label
var _barter_hint: Label
var _barter_subject: PartyMember
## Set once the exit transition starts. The shop is freed when it ends.
var _leaving := false


func _uses_ledger_style() -> bool:
	return true


func _focus_first_control() -> void:
	# Let the nested catalog finish layout before focus-follow computes its scroll.
	await get_tree().process_frame
	await get_tree().process_frame
	super._focus_first_control()


func _build() -> void:
	_add_opaque_backdrop()
	var vbox := _make_shell_window("Shop")
	# The vendor eyebrow and the purse were already a header row; they belong in the
	# shell's Header rather than a hand-spaced row at the top of the body.
	var header_note := Label.new()
	header_note.text = "VENDOR LEDGER"
	header_note.theme_type_variation = "EyebrowLabel"
	shell_header.add_child(header_note)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell_header.add_child(header_spacer)
	_gp_label = Label.new()
	_gp_label.theme_type_variation = "StatLabel"
	shell_header.add_child(_gp_label)
	_update_gp_label(GameState.gp)
	GameState.gp_changed.connect(_update_gp_label)

	_barter_label = Label.new()
	_barter_label.name = "BarterReadout"
	_barter_label.theme_type_variation = "StatLabel"
	_barter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_barter_label)
	_barter_hint = Label.new()
	_barter_hint.name = "BarterHint"
	_barter_hint.theme_type_variation = "MutedLabel"
	_barter_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_barter_hint)

	_status_label = Label.new()
	_status_label.theme_type_variation = "MutedLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)
	_treatment_notice = TreatmentNoticeScene.instantiate() as TreatmentNoticeScript
	vbox.add_child(_treatment_notice)

	_catalog = VBoxContainer.new()
	_catalog.theme_type_variation = "ScreenContentColumn"
	_catalog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.name = "CatalogScroll"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	scroll.add_child(_catalog)
	_add_back_button(vbox)
	_treatment_notice.dismissed.connect(shell_back_button.grab_focus)
	GameState.party_changed.connect(_on_party_changed)
	GameState.locale_changed.connect(_on_locale_changed)
	Renown.renown_changed.connect(_on_renown_changed)
	Reputation.reputation_changed.connect(_on_reputation_changed)
	_on_party_changed()


## A leaving shop keeps the rows it shows. The barter readout listens to party, Renown and
## Reputation changes, which can still arrive during the exit fade; rebuilding then would only
## detach rows that are about to be freed with the screen.
func play_exit() -> void:
	_leaving = true
	super()


func _exit_tree() -> void:
	if _barter_subject != null and _barter_subject.changed.is_connected(_render_catalog):
		_barter_subject.changed.disconnect(_render_catalog)


func _on_party_changed() -> void:
	if _barter_subject != null and _barter_subject.changed.is_connected(_render_catalog):
		_barter_subject.changed.disconnect(_render_catalog)
	# Match barter_ratio()'s subject, not the first slot in a reordered party.
	_barter_subject = GameState.protagonist()
	if _barter_subject != null:
		_barter_subject.changed.connect(_render_catalog)
	_render_catalog()


func _on_renown_changed(kind: StringName, _total: float, _event: RenownEvent) -> void:
	if kind == &"karma":
		_render_catalog()


func _on_reputation_changed(faction: String, _standing: float, _event: ReputationEvent) -> void:
	if faction == str(VendorData.vendor(_vendor_id).get("faction_id", "")):
		_render_catalog()


func _on_locale_changed(_locale: String) -> void:
	_render_catalog()


func _update_barter_readout() -> void:
	var ratio := GameState.barter_ratio()
	var subject := GameState.protagonist()
	var subject_name := subject.display_name if subject != null else tr("NO LEADER")
	var percent := String.num(ratio * SkillCheck.MAX_EFFECTIVE_PERCENT, 2).trim_suffix(".0")
	# Character build (owner 2026-12-21): Haggler and Company Brat scale the trader's prices.
	var scales := GameState.barter_scales()
	var buy_scale := float(scales.get("buy_scale", 1.0))
	var sell_scale := float(scales.get("sell_scale", 1.0))
	_barter_label.text = tr("BARTER  ·  %s  ·  SWAY %s%%  ·  BUY ×%.2f / SELL ×%.2f") % [
		subject_name, percent,
		VendorData.barter_multiplier(true, ratio) * buy_scale,
		VendorData.barter_multiplier(false, ratio) * sell_scale,
	]
	_barter_hint.text = tr("NO BARTER ADJUSTMENT")
	_barter_hint.visible = is_zero_approx(ratio) and is_equal_approx(buy_scale, 1.0) \
		and is_equal_approx(sell_scale, 1.0)


## Keeps the two existing starting-town doors compatible without hardcoded stock.
func configure_shop(shop_type: String) -> void:
	if is_instance_valid(_treatment_notice):
		_treatment_notice.clear_notice()
	if is_instance_valid(_status_label):
		_status_label.text = ""
	if LEGACY_SHOPS.has(shop_type):
		_vendor_id = LEGACY_SHOPS[shop_type]
	elif not VendorData.vendor(shop_type).is_empty():
		_vendor_id = shop_type
	else:
		_vendor_id = VendorIdsData.LOAM_AND_LANTERN
	if _catalog != null:
		_render_catalog()


func configure_vendor(vendor_id: String) -> void:
	configure_shop(vendor_id)


func vendor_id() -> String:
	return _vendor_id


func catalog_entries() -> Array[Dictionary]:
	return GameState.available_vendor_stock(_vendor_id)


## D5 Mirror Rewriting (#98, owner-homed here 2026-08-24): one respec per chapter,
## refunds a chosen member's advancement points. Rendered only for shop_type
## "mirror"; vendor catalogs are untouched.
var _mirror_shop := false
var _rewrite_member_pick: OptionButton


func configure_mirror_shop() -> void:
	_mirror_shop = true
	if _catalog != null:
		_render_catalog()


func _render_mirror_rewriting() -> void:
	var row := HBoxContainer.new()
	row.name = "MirrorRewritingRow"
	var label := Label.new()
	label.text = "Mirror Rewriting — unspend every advancement point (once this chapter)"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	_rewrite_member_pick = OptionButton.new()
	for index in GameState.party.size():
		var member: PartyMember = GameState.party[index]
		_rewrite_member_pick.add_item(member.display_name, index)
	row.add_child(_rewrite_member_pick)
	var button := Button.new()
	button.name = "MirrorRewritingButton"
	button.text = "Rewrite"
	button.disabled = not GameState.mirror_rewriting_available() or GameState.party.is_empty()
	button.pressed.connect(_on_mirror_rewriting)
	row.add_child(button)
	_catalog.add_child(row)


func _on_mirror_rewriting() -> void:
	if _rewrite_member_pick == null or GameState.party.is_empty():
		return
	var index := clampi(_rewrite_member_pick.selected, 0, GameState.party.size() - 1)
	var member: PartyMember = GameState.party[index]
	var result := GameState.use_mirror_rewriting(member)
	if _status_label != null:
		_status_label.text = (
			"The mirror gives back %d point%s." % [
				int(result.get("refunded_points", 0)),
				"" if int(result.get("refunded_points", 0)) == 1 else "s",
			]
			if bool(result.get("allowed", false))
			else str(result.get("message", "The mirror stays still."))
		)
	_render_catalog()


func _render_catalog() -> void:
	if _catalog == null or _leaving or not is_inside_tree():
		return
	_update_barter_readout()
	var focused := get_viewport().gui_get_focus_owner()
	var focus_name := ""
	if focused != null and _catalog.is_ancestor_of(focused):
		focus_name = str(focused.name)
		_restore_catalog_focus.call_deferred(focus_name)
	for child in _catalog.get_children():
		_catalog.remove_child(child)
		child.queue_free()
	if _mirror_shop:
		_render_mirror_rewriting()

	var vendor := VendorData.vendor(_vendor_id)
	if vendor.is_empty():
		_catalog.add_child(_section("VENDOR UNAVAILABLE"))
		return
	var band := VendorData.current_band(_vendor_id)
	var status := GameState.vendor_trade_status(_vendor_id)
	_catalog.add_child(_section(str(vendor["display_name"]).to_upper()))
	var intro := Label.new()
	# Site names seeded from scene identifiers ("ItemShop building") are not
	# player prose — capitalize() renders them as words; authored prose names
	# pass through unchanged.
	intro.text = "%s  ·  %s STANDING" % [
		str(vendor["site_name"]).capitalize(), String(band).to_upper()
	]
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_catalog.add_child(intro)
	var restock: Dictionary = vendor.get("restock", {})
	var note := Label.new()
	note.text = "%s  ·  RESTOCK %s" % [
		"OFFERINGS" if str(vendor.get("trade_mode", "")) == "offering" else "BUY / SELL",
		str(restock.get("mode", "unknown")).replace("_", " ").to_upper(),
	]
	note.theme_type_variation = "MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_catalog.add_child(note)
	_catalog.add_child(HSeparator.new())
	_render_treatment()

	if not bool(status.get("allowed", false)):
		var refusal := Label.new()
		refusal.text = str(status.get("reason", "TRADE UNAVAILABLE"))
		refusal.theme_type_variation = "MutedLabel"
		refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_catalog.add_child(refusal)
		return

	var stock := catalog_entries()
	if stock.is_empty():
		var empty := Label.new()
		empty.text = "NO STOCK IS AVAILABLE AT THIS STANDING."
		empty.theme_type_variation = "MutedLabel"
		_catalog.add_child(empty)
		return
	for entry: Dictionary in stock:
		_add_stock_entry(entry, str(vendor.get("trade_mode", "commerce")))


func _restore_catalog_focus(node_name: String) -> void:
	# Treatment receipts deliberately take focus until dismissed.
	if _treatment_notice.visible:
		return
	var previous := _catalog.find_child(node_name, true, false) as Button
	if previous != null and not previous.disabled:
		previous.grab_focus()
	else:
		shell_back_button.grab_focus()


## 10B: the provider's treatment cards, one row per serious injury in the party. The quote
## shown is the quote charged: the button carries the exact cost from `InjuryTreatment.quote`
## and commit refuses a changed price instead of charging it.
func _render_treatment() -> void:
	var cards := InjuryTreatment.cards_for_provider(_vendor_id)
	if cards.is_empty():
		return
	_catalog.add_child(_section("TREATMENT"))
	var rows := InjuryTreatment.treatable_rows(GameState)
	if rows.is_empty():
		var none := Label.new()
		none.text = "NO SERIOUS INJURIES IN THE PARTY."
		none.theme_type_variation = "MutedLabel"
		_catalog.add_child(none)
		_catalog.add_child(HSeparator.new())
		return
	for row: Dictionary in rows:
		for card_id: String in cards:
			_add_treatment_row(row, card_id)
	_catalog.add_child(HSeparator.new())


func _add_treatment_row(row: Dictionary, card_id: String) -> void:
	var member: PartyMember = row["member"]
	var location: String = row["location"]
	var record: Dictionary = row["record"]
	var identity := CombatInjury.record_identity(record)
	var intent := {
		"patient_id": str(member.id), "instance_id": identity["instance_id"], "revision": identity["revision"],
		"card_id": card_id, "provider_id": _vendor_id,
	}
	var quoted := InjuryTreatment.quote(intent, GameState, _combat_active())
	var box := VBoxContainer.new()
	box.name = "Treatment_%s_%s_%s" % [str(member.id), location, card_id]
	box.theme_type_variation = "LedgerColumn"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.theme_type_variation = "LedgerRow"
	box.add_child(top)
	var title := Label.new()
	title.text = "%s  ·  %s  ·  SERIOUS" % [member.display_name.to_upper(), location.to_upper()]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.theme_type_variation = "HeadingLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var cost: Dictionary = quoted.get("cost", {"gp": int(InjuryTreatment.CARDS[card_id].get("gp", 0))})
	var button := _menu_button(top, "TREAT  ·  %d SILVER" % int(cost.get("gp", 0)), _treat.bind(intent, cost))
	button.name = "Treat_%s_%s_%s" % [str(member.id), location, card_id]
	button.custom_minimum_size = Vector2(155, DS.CONTROL_H)
	button.disabled = not bool(quoted.get("allowed", false))
	var meta := Label.new()
	var lifts: Array = quoted.get("lifts", InjuryTreatment._restrictions(record))
	meta.text = "%s  ·  LIFTS %s" % [
		str(InjuryTreatment.CARDS[card_id].get("display_name", card_id)).to_upper(),
		" / ".join(PackedStringArray(lifts)).replace("_", " ").to_upper() if not lifts.is_empty() else "NOTHING LISTED",
	]
	meta.theme_type_variation = "MutedLabel"
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(meta)
	if not bool(quoted.get("allowed", false)):
		var why := Label.new()
		var alternative := str(quoted.get("alternative", ""))
		why.text = str(quoted.get("message", "UNAVAILABLE")).to_upper()
		if not alternative.is_empty():
			why.text += "  ·  " + alternative.to_upper()
		why.theme_type_variation = "MutedLabel"
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(why)
	_catalog.add_child(box)


func _treat(intent: Dictionary, expected_cost: Dictionary) -> void:
	_treatment_notice.clear_notice()
	var confirmed := intent.duplicate(true)
	confirmed["expected_cost"] = expected_cost
	var result := InjuryTreatment.commit(confirmed, GameState, _combat_active())
	if not bool(result.get("allowed", false)):
		_status_label.text = "%s  ·  %s" % [
			str(result.get("blocked_by", "refused")).replace("_", " ").to_upper(), str(result.get("message", "")),
		]
		_render_catalog()
		return
	_status_label.text = "TREATED  ·  %s %s  ·  -%d SILVER" % [
		str(InjuryTreatment.member_by_id(GameState, str(result["patient_id"])).display_name).to_upper(),
		str(result["location"]).to_upper(), int(result["paid"]["gp"]),
	]
	_render_catalog()
	_treatment_notice.show_result(result, InjuryTreatment.member_by_id(GameState, str(result["patient_id"])).display_name)


static func _combat_active() -> bool:
	return Battle.session_active or (Battle.controller != null and not Battle.ended)


func _add_stock_entry(entry: Dictionary, trade_mode: String) -> void:
	var row := VBoxContainer.new()
	row.theme_type_variation = "LedgerColumn"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.theme_type_variation = "LedgerRow"
	row.add_child(top)
	var title := Label.new()
	title.text = str(entry["name"])
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.theme_type_variation = "HeadingLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	var item_id := str(entry["id"])
	var quantity := int(entry["quantity"])
	var buy_price := int(entry["buy_price"])
	var buy_verb := "OFFER" if trade_mode == "offering" else "BUY"
	var buy := _menu_button(top, "%s  ·  %d SILVER" % [buy_verb, buy_price], _buy.bind(entry))
	buy.name = "Buy_" + item_id.replace("/", "_")
	buy.custom_minimum_size = Vector2(155, DS.CONTROL_H)
	buy.disabled = quantity <= 0 or not GameState.can_afford(buy_price)

	var sell_price := int(entry["sell_price"])
	var accepts_sales := trade_mode == "commerce" and VendorData.accepts_sales(_vendor_id, item_id)
	if accepts_sales:
		var sell := _menu_button(top, "SELL  ·  %d SILVER" % sell_price, _sell.bind(entry))
		sell.name = "Sell_" + item_id.replace("/", "_")
		sell.custom_minimum_size = Vector2(155, DS.CONTROL_H)
		sell.disabled = GameState.item_count(item_id) <= 0

	var base_prices: PackedStringArray = []
	if buy_price != int(entry["base_buy_price"]):
		base_prices.append(
			(tr("BASE OFFER  ·  %d SILVER") if trade_mode == "offering" else tr("BASE BUY  ·  %d SILVER"))
			% int(entry["base_buy_price"])
		)
	if accepts_sales and sell_price != int(entry["base_sell_price"]):
		base_prices.append(tr("BASE SELL  ·  %d SILVER") % int(entry["base_sell_price"]))
	if not base_prices.is_empty():
		var base := Label.new()
		base.name = "BasePrice_" + item_id.replace("/", "_")
		base.text = "  /  ".join(base_prices)
		base.theme_type_variation = "MutedLabel"
		base.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(base)

	var use_label := str(entry.get("equip_slot", entry.get("rarity", "item"))).replace("_", " ")
	var meta := Label.new()
	meta.text = "%s  ·  STOCK %d  ·  CARRY %d" % [
		use_label.to_upper(),
		quantity,
		GameState.item_count(item_id),
	]
	meta.theme_type_variation = "MutedLabel"
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(meta)
	var description := Label.new()
	description.text = str(entry["description"])
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(description)
	_catalog.add_child(_ledger_panel(row, "Stock_" + item_id.replace("/", "_"), true))


func _buy(entry: Dictionary) -> void:
	var result := GameState.buy_from_vendor(_vendor_id, str(entry["id"]))
	if not bool(result.get("ok", false)):
		_status_label.text = _failure_text(result)
		_render_catalog()
		return
	_status_label.text = "PURCHASED  ·  %s  ·  -%d SILVER" % [
		str(entry["name"]).to_upper(), int(result["price"])
	]
	_render_catalog()


func _sell(entry: Dictionary) -> void:
	var result := GameState.sell_to_vendor(_vendor_id, str(entry["id"]))
	if not bool(result.get("ok", false)):
		_status_label.text = _failure_text(result)
		_render_catalog()
		return
	_status_label.text = "SOLD  ·  %s  ·  +%d SILVER" % [
		str(entry["name"]).to_upper(), int(result["price"])
	]
	_render_catalog()


func _failure_text(result: Dictionary) -> String:
	var message := str(result.get("message", ""))
	if not message.is_empty():
		return "%s  ·  %s" % [str(result.get("reason", "FAILED")).to_upper(), message]
	return str(result.get("reason", "TRANSACTION FAILED")).replace("_", " ").to_upper()


func _update_gp_label(value: int) -> void:
	if _gp_label != null:
		_gp_label.text = "SILVER  %03d" % value
