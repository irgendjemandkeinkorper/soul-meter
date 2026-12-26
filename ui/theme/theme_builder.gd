class_name ThemeBuilder
extends RefCounted
## Builds the runtime Theme from the DS tokens (ui/theme/ds.gd).
## Per the architecture guardrails: type variations, never per-node overrides.
## Variations provided: TitleLabel, HeadingLabel, EyebrowLabel, QuoteLabel, StatLabel,
## MutedLabel, main-menu mirror treatments, NPC portrait variations, DangerButton,
## BronzeButton, DialogueChoice, DialogueLinePanel, and BattleHud layouts. Every framed
## control uses a project-owned, 16px-margined notched nine-patch; nodes never carry
## stylebox overrides.

const NOTCHED_ATLAS := preload("res://assets/ui/notched_nine_patch_atlas.svg")
const NOTCHED_TILE_SIZE := 64.0
const FOCUS_RING_TILE := 31


static func build() -> Theme:
	var t := Theme.new()

	var display: FontFile = load(DS.FONT_DISPLAY)
	var body: FontFile = load(DS.FONT_BODY)
	var quote: FontFile = load(DS.FONT_QUOTE)
	var numeric: FontFile = load(DS.FONT_NUMERIC)

	# Body serif is the default face; display serif is opt-in via variations/controls.
	t.default_font = body
	t.default_font_size = DS.FS_400

	# ---- Panels: stone slab, iron trim, sharp corners, heavy shadow ----
	var panel := StyleBoxTexture.new()
	panel.texture = load("res://assets/blockout/notched_panel.svg")
	panel.texture_margin_left = 16.0
	panel.texture_margin_top = 16.0
	panel.texture_margin_right = 16.0
	panel.texture_margin_bottom = 16.0
	panel.set_content_margin_all(DS.PANEL_PAD)
	t.set_stylebox("panel", "PanelContainer", panel)

	# Main-menu button column (#201): rhythm via type variation, not a per-node override.
	t.add_type("MainMenuColumn")
	t.set_type_variation("MainMenuColumn", "VBoxContainer")
	t.set_constant("separation", "MainMenuColumn", DS.CONTROL_GAP)
	t.add_type("MainMenuSafeMargin")
	t.set_type_variation("MainMenuSafeMargin", "MarginContainer")
	for margin_name: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		t.set_constant(margin_name, "MainMenuSafeMargin", DS.SPACE_9)
	t.add_type("MainMenuMirrorFrame")
	t.set_type_variation("MainMenuMirrorFrame", "PanelContainer")
	t.set_stylebox("panel", "MainMenuMirrorFrame", _notched_style(27, DS.SPACE_8, DS.SPACE_9))
	t.add_type("MainMenuButtonWell")
	t.set_type_variation("MainMenuButtonWell", "PanelContainer")
	t.set_stylebox("panel", "MainMenuButtonWell", _notched_style(26, DS.SPACE_5, DS.SPACE_6))
	t.add_type("MainMenuTitleColumn")
	t.set_type_variation("MainMenuTitleColumn", "VBoxContainer")
	t.set_constant("separation", "MainMenuTitleColumn", DS.SPACE_2)

	# Main-menu controls retain the canonical button states, with the larger rail
	# proportions reserved for the entry screen.
	t.add_type("MainMenuButton")
	t.set_type_variation("MainMenuButton", "Button")
	t.set_font("font", "MainMenuButton", display)
	t.set_font_size("font_size", "MainMenuButton", DS.FS_300)
	t.add_type("MainMenuPrimaryButton")
	t.set_type_variation("MainMenuPrimaryButton", "Button")
	t.set_font("font", "MainMenuPrimaryButton", display)
	t.set_font_size("font_size", "MainMenuPrimaryButton", DS.FS_300)
	t.set_stylebox("normal", "MainMenuPrimaryButton", _notched_style(17, DS.SPACE_4, DS.SPACE_6))
	t.set_stylebox("hover", "MainMenuPrimaryButton", _notched_style(18, DS.SPACE_4, DS.SPACE_6))
	t.set_stylebox("pressed", "MainMenuPrimaryButton", _notched_style(12, DS.SPACE_4, DS.SPACE_6))
	t.set_stylebox("focus", "MainMenuPrimaryButton", _notched_style(13, DS.SPACE_4, DS.SPACE_6))
	t.set_stylebox("disabled", "MainMenuPrimaryButton", _notched_style(14, DS.SPACE_4, DS.SPACE_6))
	t.set_color("font_color", "MainMenuPrimaryButton", DS.TEXT_ON_METAL)
	t.set_color("font_hover_color", "MainMenuPrimaryButton", DS.TEXT_ON_METAL)
	t.set_color("font_pressed_color", "MainMenuPrimaryButton", DS.PARCHMENT)
	t.set_color("font_focus_color", "MainMenuPrimaryButton", DS.TEXT_ON_METAL)

	# Character creation Form 7: every wizard page uses these semantic layout and
	# frame variations so dynamically-built controls carry no local style overrides.
	t.add_type("ChargenStepRail")
	t.set_type_variation("ChargenStepRail", "HBoxContainer")
	t.set_constant("separation", "ChargenStepRail", DS.SPACE_3)
	t.add_type("ChargenStepMarker")
	t.set_type_variation("ChargenStepMarker", "Label")
	t.set_font("font", "ChargenStepMarker", numeric)
	t.set_font_size("font_size", "ChargenStepMarker", DS.FS_100)
	t.set_color("font_color", "ChargenStepMarker", DS.ASH_DIM)
	t.add_type("ChargenPage")
	t.set_type_variation("ChargenPage", "HBoxContainer")
	t.set_constant("separation", "ChargenPage", DS.SPACE_8)
	t.add_type("ChargenIllustrationFrame")
	t.set_type_variation("ChargenIllustrationFrame", "PanelContainer")
	t.set_stylebox("panel", "ChargenIllustrationFrame", _notched_style(27, DS.SPACE_8))
	t.add_type("ChargenIllustrationColumn")
	t.set_type_variation("ChargenIllustrationColumn", "VBoxContainer")
	t.set_constant("separation", "ChargenIllustrationColumn", DS.SPACE_6)
	t.add_type("ChargenIllustrationTitle")
	t.set_type_variation("ChargenIllustrationTitle", "Label")
	t.set_font("font", "ChargenIllustrationTitle", display)
	t.set_font_size("font_size", "ChargenIllustrationTitle", DS.FS_500)
	t.set_color("font_color", "ChargenIllustrationTitle", DS.GILD_2)
	t.add_type("ChargenFormColumn")
	t.set_type_variation("ChargenFormColumn", "VBoxContainer")
	t.set_constant("separation", "ChargenFormColumn", DS.SPACE_5)
	t.add_type("ChargenChoiceButton")
	t.set_type_variation("ChargenChoiceButton", "Button")
	t.set_stylebox("normal", "ChargenChoiceButton", _notched_style(26, DS.SPACE_4))
	t.set_stylebox("hover", "ChargenChoiceButton", _notched_style(28, DS.SPACE_4))
	t.set_stylebox("pressed", "ChargenChoiceButton", _notched_style(29, DS.SPACE_4))
	t.set_stylebox("focus", "ChargenChoiceButton", _notched_style(29, DS.SPACE_4))
	t.set_stylebox("disabled", "ChargenChoiceButton", _notched_style(30, DS.SPACE_4))
	# U3: the Register of Persons' Summary / Skills tabs. The open tab is selected, so it
	# takes the violet edge (DS states); the others sit quiet in iron until hovered.
	t.add_type("SheetTab")
	t.set_type_variation("SheetTab", "Button")
	t.set_stylebox("normal", "SheetTab", _notched_style(28, DS.SPACE_3, DS.SPACE_6))
	t.set_stylebox("hover", "SheetTab", _notched_style(11, DS.SPACE_3, DS.SPACE_6))
	t.set_stylebox("pressed", "SheetTab", _notched_style(29, DS.SPACE_3, DS.SPACE_6))
	t.set_stylebox("hover_pressed", "SheetTab", _notched_style(29, DS.SPACE_3, DS.SPACE_6))
	t.set_stylebox("focus", "SheetTab", _notched_style(13, DS.SPACE_3, DS.SPACE_6))
	t.add_type("ChargenPortraitButton")
	t.set_type_variation("ChargenPortraitButton", "Button")
	t.set_stylebox("normal", "ChargenPortraitButton", _notched_style(26, DS.SPACE_2))
	t.set_stylebox("hover", "ChargenPortraitButton", _notched_style(28, DS.SPACE_2))
	t.set_stylebox("pressed", "ChargenPortraitButton", _notched_style(29, DS.SPACE_2))
	t.set_stylebox("focus", "ChargenPortraitButton", _notched_style(29, DS.SPACE_2))
	t.add_type("ChargenSummaryText")
	t.set_type_variation("ChargenSummaryText", "Label")
	t.set_font("font", "ChargenSummaryText", numeric)
	t.set_font_size("font_size", "ChargenSummaryText", DS.FS_200)
	t.add_type("ChargenValidationLabel")
	t.set_type_variation("ChargenValidationLabel", "Label")
	t.set_font("font", "ChargenValidationLabel", quote)
	t.set_color("font_color", "ChargenValidationLabel", DS.GILD_2)
	t.add_type("ChargenNavigation")
	t.set_type_variation("ChargenNavigation", "HBoxContainer")
	t.set_constant("separation", "ChargenNavigation", DS.SPACE_6)
	# Chargen-on-DRAMGID leaves (docs/architecture-chargen-dramgid.md §7.5): the class-card
	# grid, the skill spend rows and their group headers. Cards are ChargenChoiceButton.
	t.add_type("ChargenCardGrid")
	t.set_type_variation("ChargenCardGrid", "GridContainer")
	t.set_constant("h_separation", "ChargenCardGrid", DS.SPACE_4)
	t.set_constant("v_separation", "ChargenCardGrid", DS.SPACE_4)
	t.add_type("ChargenSkillRow")
	t.set_type_variation("ChargenSkillRow", "HBoxContainer")
	t.set_constant("separation", "ChargenSkillRow", DS.SPACE_4)
	t.add_type("ChargenGroupHeader")
	t.set_type_variation("ChargenGroupHeader", "Label")
	t.set_font("font", "ChargenGroupHeader", display)
	t.set_font_size("font_size", "ChargenGroupHeader", DS.FS_300)
	t.set_color("font_color", "ChargenGroupHeader", DS.BRONZE_3)
	_add_chargen_register_types(t, display, numeric, quote)

	# NPC placeholder portraits. The generated roster picks one of the ten
	# Wheel-backed variants from the stable portrait id; controls only select a
	# type variation and never carry task-local theme overrides.
	t.add_type("NpcPortraitColumn")
	t.set_type_variation("NpcPortraitColumn", "VBoxContainer")
	t.set_constant("separation", "NpcPortraitColumn", DS.SPACE_2)
	for index: int in DS.WHEEL.size():
		var accent: Color = DS.WHEEL[index]["color"]
		var frame_type := "NpcPortraitFrame%d" % index
		t.add_type(frame_type)
		t.set_type_variation(frame_type, "PanelContainer")
		var portrait_frame := _notched_style(index, DS.SPACE_2)
		t.set_stylebox("panel", frame_type, portrait_frame)

		var monogram_type := "NpcPortraitMonogram%d" % index
		t.add_type(monogram_type)
		t.set_type_variation(monogram_type, "Label")
		t.set_font("font", monogram_type, display)
		t.set_font_size("font_size", monogram_type, DS.FS_700)
		t.set_color("font_color", monogram_type, accent)

	t.add_type("NpcPortraitMark")
	t.set_type_variation("NpcPortraitMark", "Label")
	t.set_font("font", "NpcPortraitMark", numeric)
	t.set_font_size("font_size", "NpcPortraitMark", DS.FS_100)
	t.set_color("font_color", "NpcPortraitMark", DS.ASH_DIM)

	# Battle HUD layout — mirror-paired columns around a fixed centre axis.
	t.add_type("BattleHudPanel")
	t.set_type_variation("BattleHudPanel", "PanelContainer")
	t.add_type("BattleHudMargin")
	t.set_type_variation("BattleHudMargin", "MarginContainer")
	for margin_name in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		t.set_constant(margin_name, "BattleHudMargin", DS.PANEL_PAD)
	t.add_type("BattleHudColumn")
	t.set_type_variation("BattleHudColumn", "VBoxContainer")
	t.set_constant("separation", "BattleHudColumn", DS.SPACE_4)
	t.add_type("BattleHudRow")
	t.set_type_variation("BattleHudRow", "HBoxContainer")
	t.set_constant("separation", "BattleHudRow", DS.SPACE_6)

	# Battle screen layout. These replace legacy per-node overrides with the
	# nearest existing spacing tokens; no task-local dimensions are introduced.
	t.add_type("BattleSafeFrame")
	t.set_type_variation("BattleSafeFrame", "MarginContainer")
	t.set_constant("margin_left", "BattleSafeFrame", DS.SPACE_9)
	t.set_constant("margin_right", "BattleSafeFrame", DS.SPACE_9)
	t.set_constant("margin_top", "BattleSafeFrame", DS.SPACE_8)
	t.set_constant("margin_bottom", "BattleSafeFrame", DS.SPACE_8)
	t.add_type("BattleLayout")
	t.set_type_variation("BattleLayout", "VBoxContainer")
	t.set_constant("separation", "BattleLayout", DS.CONTROL_GAP)
	t.add_type("BattleHeader")
	t.set_type_variation("BattleHeader", "HBoxContainer")
	t.set_constant("separation", "BattleHeader", DS.SPACE_7)
	t.add_type("BattleHeaderMargin")
	t.set_type_variation("BattleHeaderMargin", "MarginContainer")
	t.set_constant("margin_left", "BattleHeaderMargin", DS.SPACE_5)
	t.set_constant("margin_right", "BattleHeaderMargin", DS.SPACE_5)
	t.set_constant("margin_top", "BattleHeaderMargin", DS.SPACE_4)
	t.set_constant("margin_bottom", "BattleHeaderMargin", DS.SPACE_4)
	t.add_type("BattleRail")
	t.set_type_variation("BattleRail", "HBoxContainer")
	t.set_constant("separation", "BattleRail", DS.CONTROL_GAP)
	t.add_type("BattleColumn")
	t.set_type_variation("BattleColumn", "VBoxContainer")
	t.set_constant("separation", "BattleColumn", DS.SPACE_4)
	t.add_type("BattleTightColumn")
	t.set_type_variation("BattleTightColumn", "VBoxContainer")
	t.set_constant("separation", "BattleTightColumn", DS.SPACE_3)
	# The active-unit plate's stats read as two short columns so the top rail stays compact.
	t.add_type("BattleStatGrid")
	t.set_type_variation("BattleStatGrid", "GridContainer")
	t.set_constant("h_separation", "BattleStatGrid", DS.SPACE_6)
	t.set_constant("v_separation", "BattleStatGrid", DS.SPACE_1)
	t.add_type("BattleActionGrid")
	t.set_type_variation("BattleActionGrid", "GridContainer")
	t.set_constant("h_separation", "BattleActionGrid", DS.SPACE_4)
	t.set_constant("v_separation", "BattleActionGrid", DS.SPACE_4)
	t.add_type("BattlePanelMargin")
	t.set_type_variation("BattlePanelMargin", "MarginContainer")
	for margin_name in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		t.set_constant(margin_name, "BattlePanelMargin", DS.SPACE_5)
	t.add_type("BattlePartyMargin")
	t.set_type_variation("BattlePartyMargin", "MarginContainer")
	t.set_constant("margin_left", "BattlePartyMargin", DS.SPACE_5)
	t.set_constant("margin_right", "BattlePartyMargin", DS.SPACE_5)
	t.set_constant("margin_top", "BattlePartyMargin", DS.SPACE_3)
	t.set_constant("margin_bottom", "BattlePartyMargin", DS.SPACE_3)
	t.add_type("BattlePartyRow")
	t.set_type_variation("BattlePartyRow", "HBoxContainer")
	t.set_constant("separation", "BattlePartyRow", DS.SPACE_5)

	# Shared screen and ledger layouts. Screen scripts select these variations;
	# all visual values remain centralized here and come from DS tokens.
	t.add_type("ScreenWindowMargin")
	t.set_type_variation("ScreenWindowMargin", "MarginContainer")
	for margin_name in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		t.set_constant(margin_name, "ScreenWindowMargin", DS.PANEL_PAD)
	t.add_type("ScreenContentColumn")
	t.set_type_variation("ScreenContentColumn", "VBoxContainer")
	t.set_constant("separation", "ScreenContentColumn", DS.CONTROL_GAP)

	# M2 full-screen shell — Screen > MarginContainer(20) > VBox(16) with exactly
	# Header / Body / HudBar. See design/ui-shell-conventions.md. Separate from the
	# ScreenWindow* variations above, which style the older centred-panel window.
	t.add_type("ScreenShellMargin")
	t.set_type_variation("ScreenShellMargin", "MarginContainer")
	for margin_name in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		t.set_constant(margin_name, "ScreenShellMargin", DS.PANEL_PAD)
	t.add_type("ScreenShellColumn")
	t.set_type_variation("ScreenShellColumn", "VBoxContainer")
	t.set_constant("separation", "ScreenShellColumn", DS.SPACE_6)
	t.add_type("ScreenHeader")
	t.set_type_variation("ScreenHeader", "HBoxContainer")
	t.set_constant("separation", "ScreenHeader", DS.SPACE_6)
	t.add_type("ScreenHudBar")
	t.set_type_variation("ScreenHudBar", "HBoxContainer")
	t.set_constant("separation", "ScreenHudBar", DS.SPACE_6)
	t.add_type("MirrorPairRow")
	t.set_type_variation("MirrorPairRow", "HBoxContainer")
	t.set_constant("separation", "MirrorPairRow", DS.SPACE_6)
	t.add_type("LedgerColumn")
	t.set_type_variation("LedgerColumn", "VBoxContainer")
	t.set_constant("separation", "LedgerColumn", DS.SPACE_4)
	t.add_type("LedgerHistory")
	t.set_type_variation("LedgerHistory", "VBoxContainer")
	t.set_constant("separation", "LedgerHistory", DS.SPACE_5)
	# U3: a journal entry's title, objective and who/where lines sit close together; the
	# column's own separation spaces one entry from the next.
	t.add_type("JournalEntry")
	t.set_type_variation("JournalEntry", "VBoxContainer")
	t.set_constant("separation", "JournalEntry", DS.SPACE_2)

	# Registry-driven world map. Screen nodes only select these semantic roles;
	# route and marker geometry remains in the map control and uses DS tokens.
	t.add_type("WorldMapColumns")
	t.set_type_variation("WorldMapColumns", "HBoxContainer")
	t.set_constant("separation", "WorldMapColumns", DS.CONTROL_GAP)
	t.add_type("WorldMapField")
	t.set_type_variation("WorldMapField", "PanelContainer")
	t.set_stylebox("panel", "WorldMapField", _notched_style(19, DS.SPACE_2))
	t.add_type("WorldMapSidebar")
	t.set_type_variation("WorldMapSidebar", "PanelContainer")
	t.set_stylebox("panel", "WorldMapSidebar", _notched_style(27, DS.PANEL_PAD))
	t.add_type("WorldMapMarker")
	t.set_type_variation("WorldMapMarker", "Button")
	t.set_stylebox("normal", "WorldMapMarker", _notched_style(21, DS.SPACE_3, DS.SPACE_4))
	t.set_stylebox("hover", "WorldMapMarker", _notched_style(22, DS.SPACE_3, DS.SPACE_4))
	t.set_stylebox("pressed", "WorldMapMarker", _notched_style(23, DS.SPACE_3, DS.SPACE_4))
	t.set_stylebox("focus", "WorldMapMarker", _notched_style(23, DS.SPACE_3, DS.SPACE_4))
	t.add_type("WorldMapCurrentMarker")
	t.set_type_variation("WorldMapCurrentMarker", "Button")
	t.set_stylebox("disabled", "WorldMapCurrentMarker", _notched_style(17, DS.SPACE_3, DS.SPACE_4))
	t.set_color("font_disabled_color", "WorldMapCurrentMarker", DS.TEXT_ON_METAL)
	t.add_type("WorldMapUndiscoveredMarker")
	t.set_type_variation("WorldMapUndiscoveredMarker", "Button")
	t.set_stylebox("disabled", "WorldMapUndiscoveredMarker", _notched_style(14, DS.SPACE_3, DS.SPACE_4))
	t.set_color("font_disabled_color", "WorldMapUndiscoveredMarker", DS.ASH_FAINT)
	t.add_type("WorldMapPartyMarker")
	t.set_type_variation("WorldMapPartyMarker", "PanelContainer")
	t.set_stylebox("panel", "WorldMapPartyMarker", _notched_style(18, DS.SPACE_2, DS.SPACE_3))
	t.add_type("WorldMapPartyLabel")
	t.set_type_variation("WorldMapPartyLabel", "Label")
	t.set_font("font", "WorldMapPartyLabel", display)
	t.set_font_size("font_size", "WorldMapPartyLabel", DS.FS_100)
	t.set_color("font_color", "WorldMapPartyLabel", DS.TEXT_ON_METAL)
	t.add_type("WorldMapLegend")
	t.set_type_variation("WorldMapLegend", "Label")
	t.set_font("font", "WorldMapLegend", display)
	t.set_font_size("font_size", "WorldMapLegend", DS.FS_100)
	t.set_color("font_color", "WorldMapLegend", DS.ASH)
	t.add_type("JourneyEncounterPanel")
	t.set_type_variation("JourneyEncounterPanel", "PanelContainer")
	t.set_stylebox("panel", "JourneyEncounterPanel", _notched_style(15, DS.PANEL_PAD))

	# ---- Buttons: iron bevel (mid-stop fill), hover = edge lights up, press = inset ----
	t.set_font("font", "Button", display)
	t.set_font_size("font_size", "Button", DS.FS_200)
	t.set_color("font_color", "Button", DS.ASH)
	t.set_color("font_hover_color", "Button", DS.PARCHMENT)
	t.set_color("font_pressed_color", "Button", DS.PARCHMENT)
	t.set_color("font_focus_color", "Button", DS.PARCHMENT)
	t.set_color("font_disabled_color", "Button", DS.ASH_FAINT)

	var btn := _notched_style(10)
	btn.content_margin_left = DS.SPACE_6
	btn.content_margin_right = DS.SPACE_6
	btn.content_margin_top = DS.SPACE_4
	btn.content_margin_bottom = DS.SPACE_4
	t.set_stylebox("normal", "Button", btn)

	var btn_hover := _notched_style(11, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("hover", "Button", btn_hover)

	var btn_pressed := _notched_style(12, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("pressed", "Button", btn_pressed)

	var btn_focus := _notched_style(13, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("focus", "Button", btn_focus)

	var btn_disabled := _notched_style(14, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("disabled", "Button", btn_disabled)

	# DangerButton — cinder accent (consequence); never mixed with violet on one control.
	t.add_type("DangerButton")
	t.set_type_variation("DangerButton", "Button")
	var dbtn := _notched_style(15, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("normal", "DangerButton", dbtn)
	var dbtn_h := _notched_style(16, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("hover", "DangerButton", dbtn_h)
	t.set_color("font_color", "DangerButton", DS.CINDER_3)

	# BronzeButton — the one ceremonial control per screen (importance = bronze).
	t.add_type("BronzeButton")
	t.set_type_variation("BronzeButton", "Button")
	var bbtn := _notched_style(17, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("normal", "BronzeButton", bbtn)
	var bbtn_h := _notched_style(18, DS.SPACE_4, DS.SPACE_6)
	t.set_stylebox("hover", "BronzeButton", bbtn_h)
	t.set_color("font_color", "BronzeButton", DS.TEXT_ON_METAL)
	t.set_color("font_hover_color", "BronzeButton", DS.TEXT_ON_METAL)

	# ---- Labels ----
	t.set_color("font_color", "Label", DS.PARCHMENT)

	t.add_type("HeroLabel")  # --type-hero: Cinzel black 58 — the title screen wordmark
	t.set_type_variation("HeroLabel", "Label")
	t.set_font("font", "HeroLabel", display)
	t.set_font_size("font_size", "HeroLabel", DS.FS_1000)

	t.add_type("TitleLabel")  # --type-title: Cinzel bold 32
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", display)
	t.set_font_size("font_size", "TitleLabel", DS.FS_800)

	t.add_type("HeadingLabel")  # --type-heading: Cinzel semibold 22
	t.set_type_variation("HeadingLabel", "Label")
	t.set_font("font", "HeadingLabel", display)
	t.set_font_size("font_size", "HeadingLabel", DS.FS_600)

	t.add_type("EyebrowLabel")  # --type-eyebrow: Cinzel 12, tracked, muted
	t.set_type_variation("EyebrowLabel", "Label")
	t.set_font("font", "EyebrowLabel", display)
	t.set_font_size("font_size", "EyebrowLabel", DS.FS_100)
	t.set_color("font_color", "EyebrowLabel", DS.ASH)

	t.add_type("QuoteLabel")  # --type-quote: Cormorant italic 19 — flavour text
	t.set_type_variation("QuoteLabel", "Label")
	t.set_font("font", "QuoteLabel", quote)
	t.set_font_size("font_size", "QuoteLabel", DS.FS_500)
	t.set_color("font_color", "QuoteLabel", DS.ASH)

	t.add_type("StatLabel")  # --type-stat: Fira Code — numbers only, exact, uncomfortable
	t.set_type_variation("StatLabel", "Label")
	t.set_font("font", "StatLabel", numeric)
	t.set_font_size("font_size", "StatLabel", DS.FS_200)
	t.set_type_variation("AimWarningLabel", "StatLabel")
	t.set_color("font_color", "AimWarningLabel", DS.CINDER_3)

	t.add_type("MutedLabel")
	t.set_type_variation("MutedLabel", "Label")
	t.set_color("font_color", "MutedLabel", DS.ASH_DIM)
	# #726: why a general perk cannot be taken yet ("Grit 4 needed — you have 3."). A sentence,
	# so the body face in ASH, not the stat face: Fira Code is for numbers only.
	t.add_type("PerkRequirementLabel")
	t.set_type_variation("PerkRequirementLabel", "Label")
	t.set_color("font_color", "PerkRequirementLabel", DS.ASH)
	t.add_type("DangerLabel")
	t.set_type_variation("DangerLabel", "Label")
	t.set_color("font_color", "DangerLabel", DS.CINDER_3)

	# Compact composed-component typography.
	t.add_type("BadgeLabel")
	t.set_type_variation("BadgeLabel", "Label")
	t.set_font("font", "BadgeLabel", display)
	t.set_font_size("font_size", "BadgeLabel", DS.FS_100)
	t.set_color("font_color", "BadgeLabel", DS.PARCHMENT)
	t.add_type("ItemSlotCaption")
	t.set_type_variation("ItemSlotCaption", "Label")
	t.set_font("font", "ItemSlotCaption", numeric)
	t.set_font_size("font_size", "ItemSlotCaption", DS.FS_100)
	t.set_color("font_color", "ItemSlotCaption", DS.PARCHMENT)
	t.add_type("InventoryColumns")
	t.set_type_variation("InventoryColumns", "HBoxContainer")
	t.set_constant("separation", "InventoryColumns", DS.CONTROL_GAP)

	# Journal and Standing use semantic label variations so state remains
	# color-independent in text while accents still follow the shared palette.
	t.add_type("PositiveLabel")
	t.set_type_variation("PositiveLabel", "Label")
	t.set_color("font_color", "PositiveLabel", DS.STATE_CONSTANT)
	t.add_type("NegativeLabel")
	t.set_type_variation("NegativeLabel", "Label")
	t.set_color("font_color", "NegativeLabel", DS.CINDER_3)
	t.add_type("RenownHeadingLabel")
	t.set_type_variation("RenownHeadingLabel", "Label")
	t.set_font("font", "RenownHeadingLabel", display)
	t.set_font_size("font_size", "RenownHeadingLabel", DS.FS_600)
	t.set_color("font_color", "RenownHeadingLabel", DS.GILD_2)
	t.add_type("InfamyHeadingLabel")
	t.set_type_variation("InfamyHeadingLabel", "Label")
	t.set_font("font", "InfamyHeadingLabel", display)
	t.set_font_size("font_size", "InfamyHeadingLabel", DS.FS_600)
	t.set_color("font_color", "InfamyHeadingLabel", DS.CINDER_3)
	for band_name: String in ["Hostile", "Cold", "Neutral", "Warm", "Allied"]:
		var type_name := "Standing%sLabel" % band_name
		t.add_type(type_name)
		t.set_type_variation(type_name, "Label")
	t.set_color("font_color", "StandingHostileLabel", DS.CINDER_3)
	t.set_color("font_color", "StandingColdLabel", DS.ASH)
	t.set_color("font_color", "StandingNeutralLabel", DS.PARCHMENT)
	t.set_color("font_color", "StandingWarmLabel", DS.STATE_CONSTANT)
	t.set_color("font_color", "StandingAlliedLabel", DS.GILD_2)

	# In-play consequence notices use semantic variations so their dynamically
	# created controls remain inside the shared design-system theme.
	t.add_type("ConsequenceNoticeStack")
	t.set_type_variation("ConsequenceNoticeStack", "VBoxContainer")
	t.set_constant("separation", "ConsequenceNoticeStack", DS.SPACE_2)
	t.add_type("ConsequenceNoticePanel")
	t.set_type_variation("ConsequenceNoticePanel", "PanelContainer")
	t.set_stylebox(
		"panel", "ConsequenceNoticePanel", _notched_style(27, DS.SPACE_3, DS.SPACE_5)
	)
	t.add_type("ConsequenceNoticeLabel")
	t.set_type_variation("ConsequenceNoticeLabel", "Label")
	t.set_font("font", "ConsequenceNoticeLabel", display)
	t.set_font_size("font_size", "ConsequenceNoticeLabel", DS.FS_200)
	t.set_color("font_color", "ConsequenceNoticeLabel", DS.PARCHMENT)

	# One bar, both modes (owner 2026-11-01): the field HUD's bottom bar grows its combat
	# parts in place. Flat sections on the bar's own stone fill, iron rules between them;
	# no notched panels inside the bar. The thin turn-order strip mirrors the bar's rule.
	t.add_type("HudBarRow")
	t.set_type_variation("HudBarRow", "HBoxContainer")
	t.set_constant("separation", "HudBarRow", DS.SPACE_5)
	t.add_type("HudBarColumn")
	t.set_type_variation("HudBarColumn", "VBoxContainer")
	t.set_constant("separation", "HudBarColumn", DS.SPACE_2)
	t.add_type("HudBarRule")
	t.set_type_variation("HudBarRule", "VSeparator")
	var bar_rule := StyleBoxLine.new()
	bar_rule.color = DS.IRON_1
	bar_rule.thickness = 1
	bar_rule.vertical = true
	bar_rule.grow_begin = -float(DS.SPACE_2)
	bar_rule.grow_end = -float(DS.SPACE_2)
	t.set_stylebox("separator", "HudBarRule", bar_rule)
	t.set_constant("separation", "HudBarRule", 1)
	t.add_type("HudBarPlate")
	t.set_type_variation("HudBarPlate", "PanelContainer")
	t.set_stylebox("panel", "HudBarPlate", StyleBoxEmpty.new())
	t.add_type("HudPlateName")
	t.set_type_variation("HudPlateName", "Label")
	t.set_font("font", "HudPlateName", display)
	t.set_font_size("font_size", "HudPlateName", DS.FS_300)
	t.set_color("font_color", "HudPlateName", DS.PARCHMENT)
	t.add_type("HudActionFlow")
	t.set_type_variation("HudActionFlow", "HFlowContainer")
	t.set_constant("h_separation", "HudActionFlow", DS.SPACE_2)
	t.set_constant("v_separation", "HudActionFlow", DS.SPACE_2)
	t.add_type("HudLockReason")
	t.set_type_variation("HudLockReason", "Label")
	t.set_font_size("font_size", "HudLockReason", DS.FS_100)
	t.set_color("font_color", "HudLockReason", DS.ASH_DIM)
	# Aim locations hosted on the bar's footer: action-button size; the armed one takes the
	# violet selection edge (#730: bronze is END TURN's).
	t.add_type("HudAimButton")
	t.set_type_variation("HudAimButton", "Button")
	t.set_font_size("font_size", "HudAimButton", DS.FS_100)
	t.set_stylebox("normal", "HudAimButton", _notched_style(10, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("hover", "HudAimButton", _notched_style(11, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("pressed", "HudAimButton", _notched_style(12, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("focus", "HudAimButton", _notched_style(13, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("disabled", "HudAimButton", _notched_style(14, DS.SPACE_1, DS.SPACE_3))
	t.add_type("HudAimButtonActive")
	t.set_type_variation("HudAimButtonActive", "Button")
	t.set_font_size("font_size", "HudAimButtonActive", DS.FS_100)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		t.set_stylebox(state, "HudAimButtonActive", _notched_style(29, DS.SPACE_1, DS.SPACE_3))
	t.set_color("font_color", "HudAimButtonActive", DS.PARCHMENT)
	t.set_color("font_hover_color", "HudAimButtonActive", DS.PARCHMENT)
	t.add_type("HudActionButton")
	t.set_type_variation("HudActionButton", "Button")
	t.set_font_size("font_size", "HudActionButton", DS.FS_100)
	t.set_stylebox("normal", "HudActionButton", _notched_style(10, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("hover", "HudActionButton", _notched_style(11, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("pressed", "HudActionButton", _notched_style(12, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("focus", "HudActionButton", _notched_style(13, DS.SPACE_1, DS.SPACE_3))
	t.set_stylebox("disabled", "HudActionButton", _notched_style(14, DS.SPACE_1, DS.SPACE_3))
	# Hotbar slots (owner 2026-11-01): the command button with room on the left for its
	# key number (HudSlotKey).
	t.add_type("HudSlotButton")
	t.set_type_variation("HudSlotButton", "Button")
	# FS_300: at FS_100 (12 px) the playtest found the commands too small to read at 1080p.
	t.set_font_size("font_size", "HudSlotButton", DS.FS_300)
	var slot_states := ["normal", "hover", "pressed", "focus", "disabled"]
	for state_index: int in slot_states.size():
		var slot_style := _notched_style(10 + state_index, DS.SPACE_1, DS.SPACE_3)
		slot_style.content_margin_left = DS.SPACE_3 + DS.SPACE_7
		t.set_stylebox(slot_states[state_index], "HudSlotButton", slot_style)
	t.add_type("HudSlotKey")
	t.set_type_variation("HudSlotKey", "Label")
	# Lining figures (the stat face): the display serif's old-style 3, 4, 5 and 7 drop below
	# the label's line.
	t.set_font("font", "HudSlotKey", numeric)
	t.set_font_size("font_size", "HudSlotKey", DS.FS_300)
	t.set_color("font_color", "HudSlotKey", DS.PARCHMENT)
	# A dimmed slot's key does nothing, so its number dims with it.
	t.add_type("HudSlotKeyDim")
	t.set_type_variation("HudSlotKeyDim", "HudSlotKey")
	t.set_color("font_color", "HudSlotKeyDim", DS.ASH_DIM)
	# Command tiles (owner 2026-11-02, item 33 follow-up: "abilities behind icons with a hover
	# tooltip"): glyph on top, the name under it, the key and the AP in the top corners; the
	# rest of the command's detail is on its hover card. The armed tile is lit so the player can
	# see which command a click on the field will use.
	for tile_type: String in ["HudCommandTile", "HudCommandTileArmed"]:
		t.add_type(tile_type)
		t.set_type_variation(tile_type, "Button")
		t.set_font("font", tile_type, display)
		t.set_font_size("font_size", tile_type, DS.FS_100)
		t.set_constant("icon_max_width", tile_type, 20)
		t.set_constant("h_separation", tile_type, DS.SPACE_1)
		t.set_color("font_disabled_color", tile_type, DS.ASH_DIM)
		t.set_color("icon_disabled_color", tile_type, DS.ASH_FAINT)
	# #730: iron buttons on the Iron Post plate. The glyph stands between the corner badges
	# (key, cost), which leaves a 64 px tile room for a two-line name. Armed is a selection, so it takes the violet edge: END TURN
	# is the bar's one bronze control.
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		t.set_stylebox(state, "HudCommandTile", _iron_button(state))
		t.set_stylebox(state, "HudCommandTileArmed", _iron_button("armed"))
	t.set_color("font_color", "HudCommandTileArmed", DS.PARCHMENT)
	t.set_color("font_hover_color", "HudCommandTileArmed", DS.PARCHMENT)
	t.set_color("font_pressed_color", "HudCommandTileArmed", DS.PARCHMENT)
	t.add_type("HudTileCost")
	t.set_type_variation("HudTileCost", "Label")
	t.set_font("font", "HudTileCost", numeric)
	t.set_font_size("font_size", "HudTileCost", DS.FS_100)
	t.set_color("font_color", "HudTileCost", DS.ASH)
	t.add_type("HudTileKey")
	t.set_type_variation("HudTileKey", "HudSlotKey")
	t.set_font_size("font_size", "HudTileKey", DS.FS_100)
	t.add_type("HudTileKeyDim")
	t.set_type_variation("HudTileKeyDim", "HudTileKey")
	t.set_color("font_color", "HudTileKeyDim", DS.ASH_DIM)
	# The command card: the chargen ability card's layout at the bar's scale.
	t.add_type("HudCommandCard")
	t.set_type_variation("HudCommandCard", "PanelContainer")
	t.set_stylebox("panel", "HudCommandCard", _notched_style(29, DS.SPACE_4, DS.SPACE_5))
	t.add_type("HudCardTitle")
	t.set_type_variation("HudCardTitle", "Label")
	t.set_font("font", "HudCardTitle", display)
	t.set_font_size("font_size", "HudCardTitle", DS.FS_400)
	t.set_color("font_color", "HudCardTitle", DS.PARCHMENT)
	t.add_type("HudCardStats")
	t.set_type_variation("HudCardStats", "Label")
	t.set_font("font", "HudCardStats", numeric)
	t.set_font_size("font_size", "HudCardStats", DS.FS_200)
	t.set_color("font_color", "HudCardStats", DS.BRONZE_3)
	t.add_type("HudCardReach")
	t.set_type_variation("HudCardReach", "Label")
	t.set_font_size("font_size", "HudCardReach", DS.FS_200)
	t.set_color("font_color", "HudCardReach", DS.ASH)
	t.add_type("HudCardEffect")
	t.set_type_variation("HudCardEffect", "Label")
	t.set_font("font", "HudCardEffect", body)
	t.set_font_size("font_size", "HudCardEffect", DS.FS_300)
	t.set_color("font_color", "HudCardEffect", DS.PARCHMENT)
	t.add_type("HudCardLock")
	t.set_type_variation("HudCardLock", "Label")
	t.set_font("font", "HudCardLock", body)
	t.set_font_size("font_size", "HudCardLock", DS.FS_200)
	t.set_color("font_color", "HudCardLock", DS.CINDER_3)
	t.add_type("HudCardHint")
	t.set_type_variation("HudCardHint", "HudCardLock")
	t.set_color("font_color", "HudCardHint", DS.GILD_2)
	# The message window: narration in the body serif, turn cues in the display face,
	# refusals in cinder (consequence), each a semantic role rather than a per-node colour.
	t.add_type("HudLogLine")
	t.set_type_variation("HudLogLine", "Label")
	t.set_font("font", "HudLogLine", body)
	t.set_font_size("font_size", "HudLogLine", DS.FS_400)
	t.set_color("font_color", "HudLogLine", DS.PARCHMENT)
	t.add_type("HudLogCue")
	t.set_type_variation("HudLogCue", "Label")
	t.set_font("font", "HudLogCue", display)
	t.set_font_size("font_size", "HudLogCue", DS.FS_200)
	t.set_color("font_color", "HudLogCue", DS.ASH)
	t.add_type("HudLogRefusal")
	t.set_type_variation("HudLogRefusal", "Label")
	t.set_font("font", "HudLogRefusal", body)
	t.set_font_size("font_size", "HudLogRefusal", DS.FS_400)
	t.set_color("font_color", "HudLogRefusal", DS.CINDER_3)
	t.add_type("HudTurnStrip")
	t.set_type_variation("HudTurnStrip", "PanelContainer")
	var strip_style := StyleBoxFlat.new()
	strip_style.bg_color = Color(DS.STONE_0, 0.82)
	strip_style.border_color = DS.IRON_2  # #730: the bronze rule is the bottom bar's
	strip_style.border_width_bottom = DS.BORDER_TRIM_W
	strip_style.content_margin_left = DS.SPACE_6
	strip_style.content_margin_right = DS.SPACE_6
	strip_style.content_margin_top = DS.SPACE_2
	strip_style.content_margin_bottom = DS.SPACE_2
	t.set_stylebox("panel", "HudTurnStrip", strip_style)
	t.add_type("HudTurnMarker")
	t.set_type_variation("HudTurnMarker", "PanelContainer")
	var marker_style := StyleBoxFlat.new()
	marker_style.bg_color = Color(DS.STONE_1, 0.0)
	marker_style.content_margin_left = DS.SPACE_3
	marker_style.content_margin_right = DS.SPACE_3
	marker_style.content_margin_top = DS.SPACE_1
	marker_style.content_margin_bottom = DS.SPACE_1
	t.set_stylebox("panel", "HudTurnMarker", marker_style)
	t.add_type("HudTurnMarkerActive")
	t.set_type_variation("HudTurnMarkerActive", "PanelContainer")
	var active_marker_style := marker_style.duplicate() as StyleBoxFlat
	active_marker_style.bg_color = DS.IRON_0
	active_marker_style.border_color = DS.IRON_3
	active_marker_style.set_border_width_all(1)
	t.set_stylebox("panel", "HudTurnMarkerActive", active_marker_style)
	t.add_type("HudTurnName")
	t.set_type_variation("HudTurnName", "Label")
	t.set_font("font", "HudTurnName", display)
	t.set_font_size("font_size", "HudTurnName", DS.FS_100)
	t.set_color("font_color", "HudTurnName", DS.ASH)
	t.add_type("HudTurnNameActive")
	t.set_type_variation("HudTurnNameActive", "Label")
	t.set_font("font", "HudTurnNameActive", display)
	t.set_font_size("font_size", "HudTurnNameActive", DS.FS_100)
	t.set_color("font_color", "HudTurnNameActive", DS.PARCHMENT)
	t.add_type("HudTurnStat")
	t.set_type_variation("HudTurnStat", "Label")
	t.set_font("font", "HudTurnStat", numeric)
	t.set_font_size("font_size", "HudTurnStat", DS.FS_100)
	t.set_color("font_color", "HudTurnStat", DS.ASH_DIM)
	t.add_type("HudPopover")
	t.set_type_variation("HudPopover", "PanelContainer")
	t.set_stylebox("panel", "HudPopover", _notched_style(27, DS.SPACE_5, DS.SPACE_6))
	t.add_type("HudPopoverColumn")
	t.set_type_variation("HudPopoverColumn", "VBoxContainer")
	t.set_constant("separation", "HudPopoverColumn", DS.SPACE_4)

	# ---- Inset wells: ItemList, ProgressBar track, LineEdit ----
	var inset := _notched_style(19, DS.SPACE_4)
	for cls in ["ItemList", "LineEdit"]:
		t.set_stylebox("panel" if cls == "ItemList" else "normal", cls, inset.duplicate())
	t.set_color("font_color", "ItemList", DS.ASH)
	t.set_color("font_selected_color", "ItemList", DS.PARCHMENT)
	var sel := _notched_style(20)
	t.set_stylebox("selected", "ItemList", sel)
	t.set_stylebox("selected_focus", "ItemList", sel.duplicate())

	# ItemSlot — 64px inventory cells: inset stone, violet selection edge.
	t.add_type("ItemSlot")
	t.set_type_variation("ItemSlot", "Button")
	var item_slot := _notched_style(21, 2)
	t.set_stylebox("normal", "ItemSlot", item_slot)
	var item_slot_hover := _notched_style(22, 2)
	t.set_stylebox("hover", "ItemSlot", item_slot_hover)
	var item_slot_pressed := _notched_style(23, 2)
	t.set_stylebox("pressed", "ItemSlot", item_slot_pressed)
	t.set_stylebox("focus", "ItemSlot", item_slot_pressed.duplicate())
	t.set_color("font_color", "ItemSlot", DS.ASH)
	t.set_color("font_hover_color", "ItemSlot", DS.PARCHMENT)
	t.set_color("font_pressed_color", "ItemSlot", DS.PARCHMENT)

	# U3: an inventory selection is violet edge-light drawn just outside the tile, so it
	# reads apart from a rare item's own thin violet frame (DS: selected = violet edge).
	var item_selection := StyleBoxFlat.new()
	item_selection.draw_center = false
	item_selection.set_border_width_all(2)
	item_selection.border_color = DS.VIOLET_4
	item_selection.set_expand_margin_all(2)
	t.add_type("ItemSelection")
	t.set_type_variation("ItemSelection", "PanelContainer")
	t.set_stylebox("panel", "ItemSelection", item_selection)

	# Reusable Badge and GLoot ItemSlot scenes choose only these semantic type
	# variations; their nodes never carry local StyleBox overrides.
	for badge_type: String in ["Badge", "BadgeZone", "BadgeWeak", "BadgeResist"]:
		t.add_type(badge_type)
		t.set_type_variation(badge_type, "PanelContainer")
	t.set_stylebox("panel", "Badge", _notched_style(19, DS.SPACE_2, DS.SPACE_4))
	t.set_stylebox("panel", "BadgeZone", _notched_style(20, DS.SPACE_2, DS.SPACE_4))
	t.set_stylebox("panel", "BadgeWeak", _notched_style(25, DS.SPACE_2, DS.SPACE_4))
	t.set_stylebox("panel", "BadgeResist", _notched_style(24, DS.SPACE_2, DS.SPACE_4))
	for rarity_type: String in ["ItemSlotCommon", "ItemSlotRare", "ItemSlotMythic"]:
		t.add_type(rarity_type)
		t.set_type_variation(rarity_type, "PanelContainer")
	t.set_stylebox("panel", "ItemSlotCommon", _notched_style(21, DS.SPACE_1))
	t.set_stylebox("panel", "ItemSlotRare", _notched_style(22, DS.SPACE_1))
	# Owner 2026-11-02: mythic is an amber edge on the dark well (atlas tile 0), like rare's
	# violet edge. It was a solid amber fill (tile 24) that hid the art and competed with the
	# screen's one bronze accent.
	t.set_stylebox("panel", "ItemSlotMythic", _notched_style(0, DS.SPACE_1))

	var track := inset.duplicate()
	track.set_content_margin_all(0)
	t.set_stylebox("background", "ProgressBar", track)
	var fill := _notched_style(24)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.add_type("HealthProgressBar")
	t.set_type_variation("HealthProgressBar", "ProgressBar")
	var health_fill := _notched_style(25)
	t.set_stylebox("fill", "HealthProgressBar", health_fill)

	# ---- HSlider: carved track + iron grabber ----
	var slider_track := inset.duplicate()
	slider_track.set_content_margin_all(2)
	t.set_stylebox("slider", "HSlider", slider_track)

	# Tooltips are carved annotations, not browser-default bubbles.
	var tooltip := _notched_style(26, DS.SPACE_4)
	t.set_stylebox("panel", "TooltipPanel", tooltip)
	t.set_font("font", "TooltipLabel", body)
	t.set_font_size("font_size", "TooltipLabel", DS.FS_200)
	t.set_color("font_color", "TooltipLabel", DS.PARCHMENT)

	# Dialogue surfaces are named variations so dynamically-created controls only
	# select a semantic role; every state remains centralized in this theme.
	t.add_type("DialogueLinePanel")
	t.set_type_variation("DialogueLinePanel", "PanelContainer")
	t.set_stylebox("panel", "DialogueLinePanel", _notched_style(27, DS.PANEL_PAD))

	t.add_type("DialogueChoice")
	t.set_type_variation("DialogueChoice", "Button")
	t.set_stylebox("normal", "DialogueChoice", _notched_style(28))
	t.set_stylebox("hover", "DialogueChoice", _notched_style(29))
	t.set_stylebox("pressed", "DialogueChoice", _notched_style(29))
	t.set_stylebox("focus", "DialogueChoice", _notched_style(29))
	t.set_stylebox("disabled", "DialogueChoice", _notched_style(30))

	# U1 conversation (owner 2026-11-01): exact effect chips, check odds, lock reasons, the
	# ledger strip and the focused choice's promise line. Numbers stay in the stat face.
	t.add_type("DialogueEffectLabel")
	t.set_type_variation("DialogueEffectLabel", "StatLabel")
	t.set_color("font_color", "DialogueEffectLabel", DS.PARCHMENT)
	t.add_type("DialogueLockReasonLabel")
	t.set_type_variation("DialogueLockReasonLabel", "StatLabel")
	t.set_color("font_color", "DialogueLockReasonLabel", DS.ASH)
	t.add_type("DialogueLedgerLabel")
	t.set_type_variation("DialogueLedgerLabel", "StatLabel")
	t.set_color("font_color", "DialogueLedgerLabel", DS.PARCHMENT)
	t.add_type("DialoguePromiseLabel")
	t.set_type_variation("DialoguePromiseLabel", "QuoteLabel")
	t.set_color("font_color", "DialoguePromiseLabel", DS.ASH)
	t.add_type("DialogueBlock")
	t.set_type_variation("DialogueBlock", "HBoxContainer")
	t.set_constant("separation", "DialogueBlock", DS.SPACE_8)
	t.add_type("DialogueColumn")
	t.set_type_variation("DialogueColumn", "VBoxContainer")
	t.set_constant("separation", "DialogueColumn", DS.SPACE_4)
	t.add_type("DialogueChoiceList")
	t.set_type_variation("DialogueChoiceList", "VBoxContainer")
	t.set_constant("separation", "DialogueChoiceList", DS.SPACE_3)
	t.add_type("DialogueChoiceRows")
	t.set_type_variation("DialogueChoiceRows", "VBoxContainer")
	t.set_constant("separation", "DialogueChoiceRows", DS.SPACE_1)
	t.add_type("DialogueChoiceMeta")
	t.set_type_variation("DialogueChoiceMeta", "HBoxContainer")
	t.set_constant("separation", "DialogueChoiceMeta", DS.SPACE_4)

	# U2 field HUD (owner 2026-11-02): world labels in the display face, key hints that leave
	# once learned, a party strip of portraits and meters, a one-line objective.
	t.add_type("WorldLabel")  # names painted over the field: Cinzel, small, outlined
	t.set_type_variation("WorldLabel", "Label")
	t.set_font("font", "WorldLabel", display)
	t.set_font_size("font_size", "WorldLabel", DS.FS_200)
	t.set_color("font_color", "WorldLabel", DS.PARCHMENT)
	t.set_color("font_outline_color", "WorldLabel", DS.VOID_0)
	t.set_constant("outline_size", "WorldLabel", DS.SPACE_2)
	t.add_type("HUDKeyHints")
	t.set_type_variation("HUDKeyHints", "HBoxContainer")
	t.set_constant("separation", "HUDKeyHints", DS.SPACE_8)
	t.add_type("HUDKeyHint")
	t.set_type_variation("HUDKeyHint", "EyebrowLabel")
	t.set_color("font_outline_color", "HUDKeyHint", DS.VOID_0)
	t.set_constant("outline_size", "HUDKeyHint", DS.SPACE_2)
	t.add_type("HUDObjectiveLabel")
	t.set_type_variation("HUDObjectiveLabel", "Label")
	t.set_font("font", "HUDObjectiveLabel", body)
	t.set_font_size("font_size", "HUDObjectiveLabel", DS.FS_300)
	t.set_color("font_color", "HUDObjectiveLabel", DS.PARCHMENT)
	t.add_type("HUDBarColumn")
	t.set_type_variation("HUDBarColumn", "VBoxContainer")
	t.set_constant("separation", "HUDBarColumn", DS.SPACE_3)
	t.add_type("HUDPartyStrip")
	t.set_type_variation("HUDPartyStrip", "HBoxContainer")
	t.set_constant("separation", "HUDPartyStrip", DS.SPACE_8)
	t.add_type("HUDPartyCard")
	t.set_type_variation("HUDPartyCard", "HBoxContainer")
	t.set_constant("separation", "HUDPartyCard", DS.SPACE_3)
	t.add_type("HUDPartyMeters")
	t.set_type_variation("HUDPartyMeters", "VBoxContainer")
	t.set_constant("separation", "HUDPartyMeters", DS.SPACE_1)
	t.add_type("HUDPartyName")
	t.set_type_variation("HUDPartyName", "EyebrowLabel")
	t.set_color("font_color", "HUDPartyName", DS.PARCHMENT)
	t.add_type("HUDPartyNumbers")
	t.set_type_variation("HUDPartyNumbers", "StatLabel")
	t.set_font_size("font_size", "HUDPartyNumbers", DS.FS_100)
	t.set_color("font_color", "HUDPartyNumbers", DS.PARCHMENT)
	_add_iron_post_types(t, display, body, quote, numeric)

	_build_editor_variations(t, display, body, numeric)
	_ring_focus_styles(t)
	return t


## The "Iron Post" look (#730, docs/design/ui-frame-iron-post-2026-12-21.md) for the combat bar,
## the dialogue panel and the field HUD bar. Menus keep their own frames until the owner rules.
static func _add_iron_post_types(
	t: Theme, display: Font, body: Font, quote: Font, numeric: Font
) -> void:
	# The frame: a riveted iron panel, and the same iron as the bottom bar, whose feet stand on
	# the screen's edge and whose bronze top rule is the screen's one bronze trim.
	var panel := _iron_frame(DS.IRON_BEVEL_LG, DS.NOTCH_LG)
	panel.shadow = DS.WELL_SHADOW
	panel.rivet = DS.IRON_RIVET
	panel.rivet_inset = DS.SPACE_4
	panel.set_content_margin_all(DS.IRON_BEVEL_LG + DS.SPACE_8)
	_set_panel(t, "IronFramePanel", panel)
	var bar := panel.duplicate() as IronFrameStyleBox
	for key: String in ["bevel", "notch_top", "shadow", "rivet"]:
		bar.set(key, panel.get(key))
	bar.notch_bottom = 0.0
	bar.rivet_inset = DS.SPACE_1
	bar.top_rule = DS.BRONZE_2
	bar.top_rule_width = DS.BORDER_TRIM_W
	t.add_type("IronBarFrame")
	t.set_type_variation("IronBarFrame", "Panel")
	t.set_stylebox("panel", "IronBarFrame", bar)
	# Wells: the dark cut the player reads out of.
	_set_panel(t, "IronWell", _iron_well(DS.SPACE_4, DS.SPACE_6))
	_set_panel(t, "IronLineWell", _iron_well(DS.SPACE_6, DS.SPACE_8))
	# Portrait frames, one per size.
	for size: Array in [
		["IronPortraitFrame", DS.IRON_BEVEL_MD, DS.NOTCH_SM],
		["IronPortraitFrameSmall", DS.IRON_BEVEL_SM, DS.NOTCH_SM],
		["HUDPortraitFrame", DS.IRON_BEVEL_XS, 0],
	]:
		var frame := _iron_frame(size[1], size[2])
		frame.plate = DS.VOID_1
		frame.iron_lit = DS.IRON_2
		frame.set_content_margin_all(size[1])
		_set_panel(t, size[0], frame)
	_set_panel(t, "DialoguePortraitCard", StyleBoxEmpty.new())

	# A skill check's chip: iron-ruled, the skill in the display face, the odds in the stat face.
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color(DS.VOID_0, 0.0)
	chip.border_color = DS.IRON_2
	chip.set_border_width_all(1)
	chip.content_margin_left = DS.SPACE_4
	chip.content_margin_right = DS.SPACE_4
	chip.content_margin_top = DS.SPACE_1
	chip.content_margin_bottom = DS.SPACE_1
	_set_panel(t, "CheckChip", chip)
	_set_label(t, "CheckChipSkill", display, DS.FS_300, DS.PARCHMENT)
	_set_label(t, "CheckChipOdds", numeric, DS.FS_300, DS.PARCHMENT)
	_set_label(t, "DialogueReplyNumber", numeric, DS.FS_500, DS.ASH)
	_set_label(t, "DialogueReplyText", body, DS.FS_600, DS.PARCHMENT)
	_set_label(t, "DialogueTagLabel", display, DS.FS_100, DS.ASH)
	_set_label(t, "DialogueRoleLabel", quote, DS.FS_500, DS.ASH)
	t.set_type_variation("DialogueReplyRow", "HBoxContainer")
	t.set_constant("separation", "DialogueReplyRow", DS.SPACE_5)
	t.set_type_variation("DialogueChoiceMargin", "MarginContainer")
	t.set_constant("margin_left", "DialogueChoiceMargin", DS.SPACE_6)
	t.set_constant("margin_right", "DialogueChoiceMargin", DS.SPACE_5)
	t.set_constant("margin_top", "DialogueChoiceMargin", DS.SPACE_4)
	t.set_constant("margin_bottom", "DialogueChoiceMargin", DS.SPACE_4)
	_set_rich_text(t, "DialogueLineText", body, DS.FS_LINE, DS.PARCHMENT)

	# The message log. Lines older than the bright six sit in HudLogHistory; while the player
	# scrolls back through the fight they lift to a readable ash.
	_set_rich_text(t, "HudLogRecent", body, DS.FS_400, DS.PARCHMENT)
	_set_rich_text(t, "HudLogHistory", body, DS.FS_400, DS.ASH_FAINT)
	_set_rich_text(t, "HudLogHistoryRead", body, DS.FS_400, DS.ASH)
	_set_label(t, "HudLogNumber", numeric, DS.FS_300, DS.CINDER_3)

	# The combat plate: meters in sunk channels.
	for meter: Array in [
		["IronHealthMeter", DS.CINDER_2],
		["IronBreathMeter", DS.METER_BREATH_B],
		["IronBalanceMeter", DS.ASH],
	]:
		t.add_type(meter[0])
		t.set_type_variation(meter[0], "ProgressBar")
		var channel := StyleBoxFlat.new()
		channel.bg_color = DS.VOID_0
		channel.border_color = DS.IRON_0
		channel.set_border_width_all(1)
		t.set_stylebox("background", meter[0], channel)
		var level := StyleBoxFlat.new()
		level.bg_color = meter[1]
		level.border_color = DS.VOID_0
		level.set_border_width_all(1)
		t.set_stylebox("fill", meter[0], level)
	t.add_type("HudInjuryBadge")
	t.set_type_variation("HudInjuryBadge", "DangerButton")
	t.set_font_size("font_size", "HudInjuryBadge", DS.FS_100)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		t.set_stylebox(state, "HudInjuryBadge", _notched_style(
			15 if state == "normal" else (13 if state == "focus" else 16), DS.SPACE_1, DS.SPACE_3
		))
	t.set_type_variation("HudPartyRow", "HBoxContainer")
	t.set_constant("separation", "HudPartyRow", DS.SPACE_3)
	t.set_type_variation("HudPartyEntry", "VBoxContainer")
	t.set_constant("separation", "HudPartyEntry", DS.SPACE_1)


static func _iron_frame(bevel: float, notch: float) -> IronFrameStyleBox:
	var frame := IronFrameStyleBox.new()
	frame.bevel = bevel
	frame.notch_top = notch
	frame.notch_bottom = notch
	return frame


static func _iron_well(vertical: float, horizontal: float) -> IronFrameStyleBox:
	var well := IronFrameStyleBox.new()
	well.plate = DS.VOID_0
	well.shadow = DS.WELL_SHADOW
	well.inner_rule = DS.IRON_0
	well.content_margin_left = horizontal
	well.content_margin_right = horizontal
	well.content_margin_top = vertical
	well.content_margin_bottom = vertical
	return well


## A command tile's iron: hover lights the edge, press darkens the metal, armed is violet.
static func _iron_button(state: String) -> IronFrameStyleBox:
	var button := _iron_frame(0.0, DS.NOTCH_SM)
	button.has_plate = false
	button.iron_lit = DS.IRON_2
	button.edge = DS.VOID_0
	match state:
		"hover":
			button.edge = DS.IRON_3
		"pressed":
			button.iron_lit = DS.IRON_0
			button.iron_mid = DS.IRON_0
		"disabled":
			button.iron_lit = DS.STONE_2
			button.iron_mid = DS.STONE_1
			button.iron_low = DS.STONE_1
		"armed", "focus":
			button.edge = DS.VIOLET_3
			button.edge_width = 2.0
	# The cost badge ("30 CT") is wider than the key, so the glyph stands left of centre.
	button.content_margin_left = DS.SPACE_1
	button.content_margin_right = DS.SPACE_5 + DS.SPACE_1
	button.content_margin_top = DS.SPACE_2
	button.content_margin_bottom = DS.SPACE_1
	return button


static func _set_panel(t: Theme, type_name: String, style: StyleBox) -> void:
	t.add_type(type_name)
	t.set_type_variation(type_name, "PanelContainer")
	t.set_stylebox("panel", type_name, style)


static func _set_label(t: Theme, type_name: String, font: Font, size: int, color: Color) -> void:
	t.add_type(type_name)
	t.set_type_variation(type_name, "Label")
	t.set_font("font", type_name, font)
	t.set_font_size("font_size", type_name, size)
	t.set_color("font_color", type_name, color)


static func _set_rich_text(t: Theme, type_name: String, font: Font, size: int, color: Color) -> void:
	t.add_type(type_name)
	t.set_type_variation(type_name, "RichTextLabel")
	t.set_font("normal_font", type_name, font)
	t.set_font_size("normal_font_size", type_name, size)
	t.set_color("default_color", type_name, color)
	t.set_constant("line_separation", type_name, DS.SPACE_1)


## Developer dock controls reuse the existing palette, fonts, spacing and notched frames.
static func _build_editor_variations(t: Theme, display: Font, body: Font, numeric: Font) -> void:
	for base: String in [
		"Tree", "TabContainer", "SplitContainer", "HSplitContainer", "VSplitContainer",
		"SpinBox", "OptionButton", "CheckBox", "TextEdit", "PopupMenu",
	]:
		var variation := "Editor" + base
		t.set_type_variation(variation, base)
		t.set_font("font", variation, numeric if base == "SpinBox" else body)
		t.set_font_size("font_size", variation, DS.FS_400)
		t.set_color("font_color", variation, DS.PARCHMENT)
		t.set_color("font_disabled_color", variation, DS.ASH_DIM)
	for base: String in ["SplitContainer", "HSplitContainer", "VSplitContainer"]:
		t.set_constant("separation", "Editor" + base, DS.SPACE_4)
	for base: String in ["Tree", "TabContainer", "PopupMenu"]:
		t.set_stylebox("panel", "Editor" + base, _notched_style(26, DS.SPACE_4))
	t.set_stylebox("selected", "EditorTree", _notched_style(29, DS.SPACE_2))
	t.set_stylebox("selected_focus", "EditorTree", _notched_style(29, DS.SPACE_2))
	t.set_color("font_selected_color", "EditorTree", DS.PARCHMENT)
	t.set_constant("v_separation", "EditorTree", DS.SPACE_3)
	for state: String in ["unselected", "hovered", "selected", "disabled"]:
		t.set_stylebox("tab_" + state, "EditorTabContainer", _notched_style(
			29 if state == "selected" else 26, DS.SPACE_4
		))
		t.set_color("font_" + state + "_color", "EditorTabContainer", DS.PARCHMENT)
	for state: String in ["normal", "focus", "read_only"]:
		t.set_stylebox(state, "EditorTextEdit", _notched_style(26, DS.SPACE_4))
	t.set_color("caret_color", "EditorTextEdit", DS.PARCHMENT)
	t.set_color("selection_color", "EditorTextEdit", DS.VIOLET_1)
	t.set_stylebox("hover", "EditorPopupMenu", _notched_style(29, DS.SPACE_4))
	t.set_type_variation("EditorPanel", "PanelContainer")
	t.set_stylebox("panel", "EditorPanel", _notched_style(26, DS.SPACE_4))
	t.set_constant("dock_width", "EditorPanel", DS.RAIL_W)
	t.set_constant("dock_height", "EditorTabContainer", DS.SLOT_SIZE_LG * 2)
	t.set_type_variation("EditorColumn", "VBoxContainer")
	t.set_constant("separation", "EditorColumn", DS.SPACE_4)
	t.set_type_variation("EditorRow", "HBoxContainer")
	t.set_constant("separation", "EditorRow", DS.SPACE_4)
	t.set_type_variation("EditorLabel", "Label")
	t.set_font("font", "EditorLabel", body)
	t.set_font_size("font_size", "EditorLabel", DS.FS_400)
	t.set_color("font_color", "EditorLabel", DS.PARCHMENT)
	t.set_type_variation("EditorHeading", "Label")
	t.set_font("font", "EditorHeading", display)
	t.set_font_size("font_size", "EditorHeading", DS.FS_400)
	t.set_type_variation("EditorButton", "Button")
	t.set_font("font", "EditorButton", display)
	t.set_font_size("font_size", "EditorButton", DS.FS_300)


## Readable ledger menus. A local theme keeps this pass scoped to the character,
## inventory, and vendor screens while sharing the established DS material language.
static func build_ledger() -> Theme:
	var t := build()
	t.default_font_size = DS.FS_600
	t.set_font_size("font_size", "Label", DS.FS_600)
	t.set_font_size("font_size", "TitleLabel", DS.FS_900)
	t.set_font_size("font_size", "HeadingLabel", DS.FS_600)
	t.set_font_size("font_size", "EyebrowLabel", DS.FS_300)
	t.set_font_size("font_size", "StatLabel", DS.FS_500)
	t.set_font_size("font_size", "QuoteLabel", DS.FS_600)
	t.set_font_size("font_size", "TooltipLabel", DS.FS_600)
	t.set_color("font_color", "MutedLabel", DS.ASH)
	for type_name: String in ["Button", "OptionButton", "CheckButton"]:
		t.set_font_size("font_size", type_name, DS.FS_400)
	t.set_font_size("font_size", "ItemList", DS.FS_600)
	t.set_constant("v_separation", "ItemList", DS.SPACE_6)
	t.set_constant("h_separation", "ItemList", DS.SPACE_5)
	for margin: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		t.set_constant(margin, "ScreenShellMargin", DS.SPACE_9)
	t.set_constant("separation", "ScreenShellColumn", DS.SPACE_8)
	t.set_constant("separation", "InventoryColumns", DS.SPACE_8)
	t.set_constant("separation", "MirrorPairRow", DS.SPACE_8)
	t.set_constant("separation", "ScreenContentColumn", DS.SPACE_6)
	t.set_constant("separation", "LedgerColumn", DS.SPACE_6)
	t.set_type_variation("LedgerPanel", "PanelContainer")
	t.set_stylebox("panel", "LedgerPanel", _notched_style(26, DS.SPACE_8))
	t.set_type_variation("LedgerInset", "PanelContainer")
	t.set_stylebox("panel", "LedgerInset", _notched_style(19, DS.SPACE_8))
	t.set_type_variation("LedgerGrid", "GridContainer")
	t.set_constant("h_separation", "LedgerGrid", DS.SPACE_8)
	t.set_constant("v_separation", "LedgerGrid", DS.SPACE_5)
	t.set_type_variation("LedgerRow", "HBoxContainer")
	t.add_type("LedgerFlow")
	t.set_type_variation("LedgerFlow", "HFlowContainer")
	t.set_constant("h_separation", "LedgerFlow", DS.SPACE_9)
	t.set_constant("v_separation", "LedgerFlow", DS.SPACE_8)
	t.set_constant("separation", "LedgerRow", DS.SPACE_6)
	t.set_type_variation("LedgerSection", "Label")
	t.set_font("font", "LedgerSection", load(DS.FONT_DISPLAY))
	t.set_font_size("font_size", "LedgerSection", DS.FS_600)
	t.set_color("font_color", "LedgerSection", DS.PARCHMENT)
	return t


## The one-screen register (chargen overhaul, owner ruling 2026-11-02): the always-visible entry
## column, the four tabs, class tiles, kit/discipline chips, ability tiles and their hover card.
static func _add_chargen_register_types(t: Theme, display: FontFile, numeric: FontFile, quote: FontFile) -> void:
	t.add_type("ChargenRegister")
	t.set_type_variation("ChargenRegister", "HBoxContainer")
	t.set_constant("separation", "ChargenRegister", DS.SPACE_8)
	t.add_type("ChargenEntryFrame")
	t.set_type_variation("ChargenEntryFrame", "PanelContainer")
	t.set_stylebox("panel", "ChargenEntryFrame", _notched_style(27, DS.SPACE_6))
	t.add_type("ChargenEntryColumn")
	t.set_type_variation("ChargenEntryColumn", "VBoxContainer")
	t.set_constant("separation", "ChargenEntryColumn", DS.SPACE_4)
	t.add_type("ChargenNameEdit")
	t.set_type_variation("ChargenNameEdit", "LineEdit")
	t.set_font("font", "ChargenNameEdit", display)
	t.set_font_size("font_size", "ChargenNameEdit", DS.FS_500)
	t.add_type("ChargenIdentityLine")
	t.set_type_variation("ChargenIdentityLine", "Label")
	t.set_font("font", "ChargenIdentityLine", quote)
	t.set_font_size("font_size", "ChargenIdentityLine", DS.FS_400)
	t.set_color("font_color", "ChargenIdentityLine", DS.BRONZE_3)
	t.add_type("ChargenMeasureGrid")
	t.set_type_variation("ChargenMeasureGrid", "GridContainer")
	t.set_constant("h_separation", "ChargenMeasureGrid", DS.SPACE_2)
	t.set_constant("v_separation", "ChargenMeasureGrid", DS.SPACE_2)
	t.add_type("ChargenMeasureCell")
	t.set_type_variation("ChargenMeasureCell", "PanelContainer")
	t.set_stylebox("panel", "ChargenMeasureCell", _notched_style(26, DS.SPACE_2))
	# The entry column's "In a fight" row: the eight slots a fight opens with (HotbarFill).
	t.add_type("ChargenHotbarGrid")
	t.set_type_variation("ChargenHotbarGrid", "GridContainer")
	t.set_constant("h_separation", "ChargenHotbarGrid", DS.SPACE_2)
	t.set_constant("v_separation", "ChargenHotbarGrid", DS.SPACE_2)
	t.add_type("ChargenHotbarSlot")
	t.set_type_variation("ChargenHotbarSlot", "Button")
	t.set_stylebox("normal", "ChargenHotbarSlot", _notched_style(26, DS.SPACE_1))
	t.set_stylebox("hover", "ChargenHotbarSlot", _notched_style(28, DS.SPACE_1))
	t.set_stylebox("pressed", "ChargenHotbarSlot", _notched_style(29, DS.SPACE_1))
	t.set_stylebox("focus", "ChargenHotbarSlot", _notched_style(29, DS.SPACE_1))
	t.set_constant("icon_max_width", "ChargenHotbarSlot", 28)
	t.add_type("ChargenTabBar")
	t.set_type_variation("ChargenTabBar", "HBoxContainer")
	t.set_constant("separation", "ChargenTabBar", DS.SPACE_3)
	t.add_type("ChargenTab")
	t.set_type_variation("ChargenTab", "Button")
	t.set_font("font", "ChargenTab", display)
	t.set_font_size("font_size", "ChargenTab", DS.FS_500)
	t.set_stylebox("normal", "ChargenTab", _notched_style(26, DS.SPACE_4, DS.SPACE_7))
	t.set_stylebox("hover", "ChargenTab", _notched_style(28, DS.SPACE_4, DS.SPACE_7))
	t.set_stylebox("pressed", "ChargenTab", _notched_style(29, DS.SPACE_4, DS.SPACE_7))
	t.set_stylebox("hover_pressed", "ChargenTab", _notched_style(29, DS.SPACE_4, DS.SPACE_7))
	t.set_stylebox("focus", "ChargenTab", _notched_style(29, DS.SPACE_4, DS.SPACE_7))
	t.set_color("font_pressed_color", "ChargenTab", DS.PARCHMENT)
	t.add_type("ChargenTabPanel")
	t.set_type_variation("ChargenTabPanel", "PanelContainer")
	t.set_stylebox("panel", "ChargenTabPanel", _notched_style(27, DS.SPACE_6, DS.SPACE_7))
	t.add_type("ChargenTabColumn")
	t.set_type_variation("ChargenTabColumn", "VBoxContainer")
	t.set_constant("separation", "ChargenTabColumn", DS.SPACE_5)
	t.add_type("ChargenTileGrid")
	t.set_type_variation("ChargenTileGrid", "GridContainer")
	t.set_constant("h_separation", "ChargenTileGrid", DS.SPACE_3)
	t.set_constant("v_separation", "ChargenTileGrid", DS.SPACE_3)
	t.add_type("ChargenTileFlow")
	t.set_type_variation("ChargenTileFlow", "HFlowContainer")
	t.set_constant("h_separation", "ChargenTileFlow", DS.SPACE_3)
	t.set_constant("v_separation", "ChargenTileFlow", DS.SPACE_3)
	for tile_type: String in ["ChargenClassTile", "ChargenChip", "ChargenAbilityTile", "ChargenAbilityTileLocked"]:
		t.add_type(tile_type)
		t.set_type_variation(tile_type, "Button")
		var margin := DS.SPACE_2 if tile_type == "ChargenChip" else DS.SPACE_3
		t.set_stylebox("normal", tile_type, _notched_style(26, margin, DS.SPACE_4))
		t.set_stylebox("hover", tile_type, _notched_style(28, margin, DS.SPACE_4))
		t.set_stylebox("pressed", tile_type, _notched_style(29, margin, DS.SPACE_4))
		t.set_stylebox("hover_pressed", tile_type, _notched_style(29, margin, DS.SPACE_4))
		t.set_stylebox("focus", tile_type, _notched_style(29, margin, DS.SPACE_4))
		t.set_stylebox("disabled", tile_type, _notched_style(30, margin, DS.SPACE_4))
		t.set_font("font", tile_type, display)
		t.set_color("font_pressed_color", tile_type, DS.PARCHMENT)
	t.set_font_size("font_size", "ChargenClassTile", DS.FS_300)
	t.set_constant("icon_max_width", "ChargenClassTile", 36)
	t.set_font_size("font_size", "ChargenChip", DS.FS_300)
	t.set_font_size("font_size", "ChargenAbilityTile", DS.FS_100)
	t.set_constant("icon_max_width", "ChargenAbilityTile", 30)
	t.set_font_size("font_size", "ChargenAbilityTileLocked", DS.FS_100)
	t.set_constant("icon_max_width", "ChargenAbilityTileLocked", 30)
	t.set_color("font_color", "ChargenAbilityTileLocked", DS.ASH_DIM)
	t.set_color("font_hover_color", "ChargenAbilityTileLocked", DS.ASH)
	t.set_color("icon_normal_color", "ChargenAbilityTileLocked", DS.ASH_FAINT)
	t.set_color("icon_hover_color", "ChargenAbilityTileLocked", DS.ASH_DIM)
	t.add_type("ChargenTileCost")
	t.set_type_variation("ChargenTileCost", "Label")
	t.set_font("font", "ChargenTileCost", numeric)
	t.set_font_size("font_size", "ChargenTileCost", DS.FS_100)
	t.set_color("font_color", "ChargenTileCost", DS.BRONZE_3)
	t.add_type("ChargenAbilityCard")
	t.set_type_variation("ChargenAbilityCard", "PanelContainer")
	t.set_stylebox("panel", "ChargenAbilityCard", _notched_style(29, DS.SPACE_5, DS.SPACE_6))
	t.add_type("ChargenCardTitle")
	t.set_type_variation("ChargenCardTitle", "Label")
	t.set_font("font", "ChargenCardTitle", display)
	t.set_font_size("font_size", "ChargenCardTitle", DS.FS_500)
	t.set_color("font_color", "ChargenCardTitle", DS.PARCHMENT)
	t.add_type("ChargenCardStats")
	t.set_type_variation("ChargenCardStats", "Label")
	t.set_font("font", "ChargenCardStats", numeric)
	t.set_font_size("font_size", "ChargenCardStats", DS.FS_200)
	t.set_color("font_color", "ChargenCardStats", DS.ASH)
	t.add_type("ChargenCardEffect")
	t.set_type_variation("ChargenCardEffect", "Label")
	t.set_font("font", "ChargenCardEffect", quote)
	t.set_font_size("font_size", "ChargenCardEffect", DS.FS_400)
	t.set_color("font_color", "ChargenCardEffect", DS.PARCHMENT)
	t.add_type("ChargenCardLock")
	t.set_type_variation("ChargenCardLock", "Label")
	t.set_font("font", "ChargenCardLock", quote)
	t.set_font_size("font_size", "ChargenCardLock", DS.FS_300)
	t.set_color("font_color", "ChargenCardLock", DS.GILD_2)
	t.add_type("ChargenBlurb")
	t.set_type_variation("ChargenBlurb", "Label")
	t.set_font("font", "ChargenBlurb", quote)
	t.set_font_size("font_size", "ChargenBlurb", DS.FS_400)
	t.set_color("font_color", "ChargenBlurb", DS.PARCHMENT)
	t.add_type("ChargenStatusLine")
	t.set_type_variation("ChargenStatusLine", "Label")
	t.set_font("font", "ChargenStatusLine", display)
	t.set_font_size("font_size", "ChargenStatusLine", DS.FS_300)
	t.set_color("font_color", "ChargenStatusLine", DS.BRONZE_3)


## Godot draws the focus box over the control's own state, so it may only be an edge: an
## opaque one hid hover, the bronze primary and which choice was selected.
static func _ring_focus_styles(t: Theme) -> void:
	for type_name: String in t.get_stylebox_type_list():
		if not t.has_stylebox("focus", type_name):
			continue
		var style := t.get_stylebox("focus", type_name) as StyleBoxTexture
		if style == null:
			continue
		var ring := style.duplicate() as StyleBoxTexture
		ring.texture = _notched_style(FOCUS_RING_TILE).texture
		t.set_stylebox("focus", type_name, ring)


static func _notched_style(
	atlas_index: int, vertical_margin: float = 0.0, horizontal_margin: float = -1.0
) -> StyleBoxTexture:
	var region := AtlasTexture.new()
	region.atlas = NOTCHED_ATLAS
	region.region = Rect2(atlas_index * NOTCHED_TILE_SIZE, 0.0, NOTCHED_TILE_SIZE, NOTCHED_TILE_SIZE)
	var style := StyleBoxTexture.new()
	style.texture = region
	style.texture_margin_left = 16.0
	style.texture_margin_top = 16.0
	style.texture_margin_right = 16.0
	style.texture_margin_bottom = 16.0
	var resolved_horizontal := vertical_margin if horizontal_margin < 0.0 else horizontal_margin
	style.content_margin_left = resolved_horizontal
	style.content_margin_right = resolved_horizontal
	style.content_margin_top = vertical_margin
	style.content_margin_bottom = vertical_margin
	return style
