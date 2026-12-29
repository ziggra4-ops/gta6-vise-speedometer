-- Unified Frameless GTA Tachometer + Big Speedometer + Analog Fuel Gauge
-- + Top-Dial Turn Signals, Bottom Headlights / TCS (ПБС) / Wipers, Vehicle Logo Watermark
-- Refactored into tables (~12 top-level locals, well under Luau's 200-local limit!)
-- TCS: Real Grip/Handling + Anti-Spin Launch Assist + ESP Lateral Damping (J to toggle)
-- GTA VI 1.0.2.1 / VISE Luau | v0.5.1
-- Hotkeys:
--   J          (0x4A) = toggle TCS (ПБС)
--   K          (0x4B) = toggle ABS
--   L          (0x4C) = toggle HUD
--   Shift + L  (0x10 + 0x4C) = toggle KM/H / MPH
--   Shift + + / Shift + Num + (0x10 + 0xBB / 0x6B) = toggle debug readout
--   F11        (0x7A) = save baseline snapshot for CHG: diff

local CFG = {
	size = 260,
	margin_right = 34,
	margin_bottom = 34,

	alpha_main = 0.80, -- 80% основні та активні елементи
	alpha_off  = 0.20, -- 20% вимкнені іконки

	-- ПБС / ESP (TCS): реальний зацеп шин (handling + friction) + антибукс на старті + гасіння заносу
	tcs_key             = 0x4A,  -- J
	tcs_default_on      = false,
	tcs_use_handling    = true,  -- використовувати VISE live handling для реального зацепу (fLowSpeedTractionLossMult = 0 тощо)
	tcs_traction_max_m  = 1.45,  -- множник fTractionCurveMax при увімкненому TCS
	tcs_traction_min_m  = 1.60,  -- множник fTractionCurveMin при увімкненому TCS
	tcs_traction_lat_m  = 1.18,  -- множник бокового зацепу
	tcs_loss_mult_m     = 0.40,  -- зменшення втрати зацепу (fTractionLossMult)
	tcs_drive_force_m   = 0.62,  -- ECU-обмеження моменту (fInitialDriveForce), щоб двигун не ревів у відсічці
	tcs_inertia_m       = 0.55,  -- гасить різкий стрибок обертів (fDriveInertia)
	tcs_upshift_m       = 1.45,  -- швидше перемикання вгору (fClutchChangeRateScaleUpShift)
	tcs_rpm_limit_frac  = 0.70,  -- частка від червоної зони, після якої TCS ріже тягу на старті
	tcs_rpm_cut_pct     = -45.0, -- зріз тяги (%), коли обороти заходять за tcs_rpm_limit_frac на старті
	tcs_friction_val    = 1.80,  -- SET_VEHICLE_FRICTION_OVERRIDE (1.0 = стандарт)
	tcs_launch_assist   = true,  -- легка передача тяги вперед при реальному буксуванні на місці (не буст!)
	tcs_launch_max_kmh  = 60.0,  -- макс. швидкість (км/год), до якої працює антибукс старту
	tcs_launch_min_acc  = 4.2,   -- м/с²: якщо газ затиснутий, а авто набирає менше цього — вважаємо буксуванням
	tcs_launch_tgt_acc  = 5.8,   -- м/с²: реалістична допомога зацепу при пробуксовці (щоб авто їхало, а не буксувало)
	tcs_min_speed_kmh   = 8.0,   -- нижче цієї швидкості ESP (антизанос) не втручається
	tcs_slip_angle_deg  = 6.5,   -- кут заносу (градуси), вище якого включається стабілізація курсу
	tcs_lat_damp        = 5.2,   -- сила гасіння бокового ковзання (1/сек)
	tcs_max_power_cut   = -35.0, -- макс. зріз тяги (%) лише під час сильного ЗАНОСУ (не на прямому старті!)
	tcs_cut_attack      = 10.0,  -- швидкість наростання зрізу тяги (1/сек)
	tcs_cut_release     = 6.0,   -- швидкість плавного повернення тяги (1/сек)
	tcs_active_hold_ms  = 320,
	tcs_throttle_vk     = 0x57,  -- W (газ)
	tcs_brake_vk        = 0x53,  -- S (гальмо — блокує антибукс, щоб не заважати бернауту)

	-- АБС (ABS): плавне прямолінійне гальмування без блокування коліс і заносу (не зачіпає ручник Space і бернаут W+S!)
	abs_key             = 0x4B,  -- K
	abs_default_on      = true,  -- як у сучасному авто: увімкнено за замовчуванням
	abs_use_handling    = true,  -- зменшує надмірний fBrakeForce, щоб колеса не блокувались миттєво
	abs_brake_force_m   = 0.72,  -- множник fBrakeForce (0.72 = менше блокування та скрипу шин)
	abs_friction_val    = 2.20,  -- підвищене тертя шин саме під час гальмування ABS
	abs_min_speed_kmh   = 4.5,   -- нижче цієї швидкості ABS не втручається
	abs_target_decel    = 10.5,  -- цільове сповільнення (м/с², ~1.07 G — чітке рівне гальмування)
	abs_lat_damp        = 8.5,   -- сильне гасіння бокового ковзання при гальмуванні (прямий курс)
	abs_pulse_hz        = 14.0,  -- частота модуляції SET_VEHICLE_BRAKE (Гц, як реальна гідравліка ABS)
	abs_active_hold_ms  = 220,

	-- Логотип авто на фоні тахометра (scripts/vehicle_logos/*.png)
	show_vehicle_logo = true,
	logo_dir = "vehicle_logos",
	logo_alpha = 0.28,
	logo_scale = 0.38,
	logo_map = {
		-- ["0xcad62db35e82d608"] = "my_car.png",
		-- ["comet"] = "pfister.png",
	},

	-- Пороги фар (для enum-повернення VEHICLE::_GET_HEADLIGHT_STATE / _GET_LIGHTS_STATE)
	headlight_low_min  = 1,
	headlight_high_min = 2,

	-- Синхронізація поворотників (тимчасово вимкнено — для увімкнення поставте true)
	show_turn_signals    = false,
	sync_native_blinkers = false,
	kb_ind_left_keys = {
		{ vk = 0x25, name = "LEFT"  }, -- стрілка вліво
		{ vk = 0xBC, name = "COMMA" }, -- , (стандарт native-input)
	},
	kb_ind_right_keys = {
		{ vk = 0x27, name = "RIGHT"  }, -- стрілка вправо
		{ vk = 0xBE, name = "PERIOD" }, -- . (стандарт native-input)
	},
	kb_veh_menu_vk   = 0x51, -- Q
	hazard_chord_ms  = 140,

	sync_native_dpad = false,
	dpad_hold_ms     = 320,
	dpad_double_ms   = 280,

	driver_only = false,
	needle_redzone_tint = true,
	speed_redzone_tint = false,
	needle_smooth = 14.0,
	fuel_smooth = 7.0,

	show_rpm_label = true,
	show_fuel_gauge = true,
	show_fuel_icon = true,
	show_fuel_liters = false,
	show_status_icons = true,
	reserve_fraction = 0.15,
	warn_fraction = 0.30,

	-- У GTA VI 1.0.2.1 немає нативу стану двірників, тому за замовчуванням працюють від дощу (MISC::GET_RAIN_LEVEL)
	wipers_from_rain = true,
	wipers_rain_threshold = 0.08,

	flag_lights_low  = -1,
	flag_lights_high = -1,
	flag_ind_left    = -1,
	flag_ind_right   = -1,
	flag_wiper       = -1,

	indicator_native_override = "",
	indicator_sig_override = "h->i32",
	wiper_native_override = "",
	wiper_sig_override = "h->b",

	hide_in_pause = true,
	hide_in_cinematic = true,
	hide_in_workshops = true,
	hide_in_radio_wheel = true,
	hide_in_phone = false,
	workshop_hide_max_kmh = 30.0,
	workshop_resume_ms = 550,
	camera_resume_ms = 350,
	sample_stale_ms = 220,

	-- Гарячі клавіші (L — приховати/показати спідометр; Shift + L — KM/H / MPH; відладка на Shift + +!)
	toggle_key       = 0x4C, -- L
	unit_key         = 0x4C, -- L (разом із unit_mod_vk = Shift)
	unit_mod_vk      = 0x10, -- Shift
	use_mph_default  = false, -- false = KM/H, true = MPH (перемикається Shift + L та зберігається в vise.storage)
	debug_key        = 0xBB, -- + (= / +)
	debug_key_numpad = 0x6B, -- Numpad +
	debug_mod_vk     = 0x10, -- Shift
	snapshot_key     = 0x7A, -- F11

	-- Координати майстерень / тюнінг-гаражів GTA VI 1.0.2.1 (резерв, якщо не прийшла подія vo-tacho:shop-open)
	workshop_markers = {
		{ -6628.4, -126.3, 7.1 }, -- Capri Classic
		{ -871.4, 973.8, 2.4 },   -- Rideout Customs
		{ -1155.3, -127.2, 1.3 }, -- Euroform Automotive
		{ -6434.1, 2601.5, 16.7 },-- Whisler Motorsport
		{ -6406.7, 2783.9, 9.7 }, -- Dirt Merchants
		{ -5520.2, 6951.9, 4.6 }, -- Ledford Motorcycle Workshop
		{ -3087.8, -6609.7, 3.3 },-- Coastal Auto Care
		{ -1842.5, 5653.4, 27.0 },-- One-Eyed Willie's
		{ -6301.0, 4232.4, 22.8 },-- Wasteland Off-Road
		{ -2248.2, 290.6, 3.4 },  -- Lowballers Customs
		{ -1605.2, 388.2, 3.4 },  -- Vice Auto Customs
		{ -2066.0, -2111.0, 4.4 },-- Two Wheel Fury Motorsports
		{ -398.6, 1689.1, 2.6 },  -- Vice Vinyl
		{ -251.8, 1956.5, 3.1 },  -- Stockyard Speedshop
	},

	font_candidates = {
		"fonts/gta_font.ttf",
		"fonts/gta_font.otf",
		"fonts/pricedown.ttf",
		"fonts/pricedown.otf",
		"fonts/Pricedown Bl.otf",
		"fonts/chalet.ttf",
		"fonts/chalet.otf",
		"fonts/ChaletLondonNineteenSixty.ttf",
		"fonts/ChaletComprime-CologneSixty.ttf",
		"pricedown.ttf",
		"chalet.ttf",
		"gta_font.ttf",
		"vo-tacho-assets/BarlowSemiCondensed-SemiBold.ttf",
		"C:/Windows/Fonts/impact.ttf",
		"C:/Windows/Fonts/bahnschrift.ttf",
		"C:/Windows/Fonts/arialbd.ttf",
		"C:/Windows/Fonts/segoeuib.ttf",
		"C:/Windows/Fonts/calibrib.ttf",
	},

	allowed_classes = {
		[0] = true, [1] = true, [2] = true, [3] = true,
		[4] = true, [5] = true, [6] = true, [7] = true,
		[8] = true, [9] = true, [10] = true, [11] = true,
		[12] = true, [17] = true, [18] = true, [19] = true,
		[20] = true,
	},

	class_profiles = {
		[0]  = { max_k = 7,  red_k = 5.6,  label_step = 1, idle_k = 0.85, gears = 5, vmax_kmh = 165 },
		[1]  = { max_k = 7,  red_k = 5.8,  label_step = 1, idle_k = 0.80, gears = 6, vmax_kmh = 185 },
		[2]  = { max_k = 7,  red_k = 5.4,  label_step = 1, idle_k = 0.78, gears = 6, vmax_kmh = 180 },
		[3]  = { max_k = 8,  red_k = 6.5,  label_step = 1, idle_k = 0.85, gears = 6, vmax_kmh = 210 },
		[4]  = { max_k = 7,  red_k = 5.5,  label_step = 1, idle_k = 0.85, gears = 5, vmax_kmh = 205 },
		[5]  = { max_k = 8,  red_k = 6.2,  label_step = 1, idle_k = 0.90, gears = 5, vmax_kmh = 215 },
		[6]  = { max_k = 9,  red_k = 7.4,  label_step = 1, idle_k = 0.95, gears = 6, vmax_kmh = 245 },
		[7]  = { max_k = 10, red_k = 8.5,  label_step = 1, idle_k = 1.05, gears = 7, vmax_kmh = 290 },
		[8]  = { max_k = 12, red_k = 10.0, label_step = 2, idle_k = 1.20, gears = 6, vmax_kmh = 225 },
		[9]  = { max_k = 6,  red_k = 4.8,  label_step = 1, idle_k = 0.78, gears = 5, vmax_kmh = 155 },
		[10] = { max_k = 5,  red_k = 4.0,  label_step = 1, idle_k = 0.65, gears = 5, vmax_kmh = 115 },
		[11] = { max_k = 6,  red_k = 4.5,  label_step = 1, idle_k = 0.70, gears = 5, vmax_kmh = 125 },
		[12] = { max_k = 6,  red_k = 4.6,  label_step = 1, idle_k = 0.72, gears = 5, vmax_kmh = 140 },
		[17] = { max_k = 6,  red_k = 4.8,  label_step = 1, idle_k = 0.72, gears = 5, vmax_kmh = 145 },
		[18] = { max_k = 8,  red_k = 6.5,  label_step = 1, idle_k = 0.85, gears = 6, vmax_kmh = 215 },
		[19] = { max_k = 5,  red_k = 4.0,  label_step = 1, idle_k = 0.65, gears = 5, vmax_kmh = 110 },
		[20] = { max_k = 5,  red_k = 3.8,  label_step = 1, idle_k = 0.60, gears = 6, vmax_kmh = 120 },
	},
}

local COL = {
	white      = { 0.98, 0.98, 1.00, CFG.alpha_main },
	red        = { 0.94, 0.14, 0.14, CFG.alpha_main },
	amber      = { 1.00, 0.68, 0.08, CFG.alpha_main },
	amber_hi   = { 1.00, 0.86, 0.20, CFG.alpha_main },
	green      = { 0.18, 0.94, 0.38, CFG.alpha_main },
	blue       = { 0.22, 0.60, 1.00, CFG.alpha_main },
	cyan       = { 0.42, 0.88, 1.00, CFG.alpha_main },
	dim        = { 0.82, 0.86, 0.92, CFG.alpha_main * 0.88 },
	icon_off   = { 0.90, 0.93, 0.98, CFG.alpha_off },
	shadow     = { 0.00, 0.00, 0.00, 0.72 * CFG.alpha_main },
	shadow_off = { 0.00, 0.00, 0.00, 0.60 * CFG.alpha_off },
	cut_on     = { 0.00, 0.00, 0.00, 0.65 * CFG.alpha_main },
	cut_off    = { 0.00, 0.00, 0.00, 0.50 * CFG.alpha_off },
}

local BUF = {
	cap = buffer.create(4),
	lvl = buffer.create(4),
	b1  = buffer.create(4),
	b2  = buffer.create(4),
}

local ST = {
	enabled = true,
	use_mph = CFG.use_mph_default,
	debug = false,
	show = false,
	hidden = false,
	last_hb_hidden = nil,
	last_hb_enabled = nil,
	cam_hide_until = 0,
	shop_hide_until = 0,
	shop_open = false,
	shop_at = nil,
	radio_open = false,
	radio_at = nil,
	phone_at = nil,
	workshop_veh = nil,
	dbg_hide = "none",
	last_ms = 0,

	veh = nil,
	cls = -1,
	reason = "none",
	prof = { max_k = 8, red_k = 6.0, label_step = 1, idle_k = 0.85, gears = 6, vmax_kmh = 200, accel = 0.0, source = "default" },
	vgears = { 45, 82, 122, 165, 212, 275 },

	spd = 0.0,
	prev_spd = 0.0,
	rpm_tgt = 0.0,
	rpm = 0.0,
	rpm_src = "none",

	fuel_ok = false,
	fuel_cap = nil,
	fuel_lvl = nil,
	fuel_tgt = 0.0,
	fuel = 0.0,

	lts_low = false,
	lts_high = false,
	lts_src = "off",
	ind_l = false,
	ind_r = false,
	ind_mask = 0,
	ind_src = "sync",
	wpr_on = false,
	wpr_src = "NO_NAT",

	slow_t = 0.15,
	scan_t = 0.30,
	hb_t = 1.0,
	sim_t = 0.0,
	pulse_t = 0.0,

	evt_ll = false, evt_lh = false, evt_la = nil,
	evt_il = false, evt_ir = false, evt_ia = nil,
	evt_wo = false, evt_wa = nil,

	syn_l = false, syn_r = false,
	kb_la = -10000, kb_ra = -10000, kb_any_at = -10000, pre_both = false,
	pl_was = false, pl_at = 0, pl_pend = false, pl_pat = 0,
	pr_was = false, pr_at = 0,

	has_pad = (vise.input and type(vise.input.pad_is_down) == "function"),
	has_pad_bg = (vise.input and type(vise.input.pad_backend) == "function"),
	has_kd = (vise.input and type(vise.input.is_key_down) == "function"),
	has_jp = (vise.input and type(vise.input.just_pressed) == "function"),
	has_pjp = (vise.input and type(vise.input.pad_just_pressed) == "function"),
	prev_vk = {},
	bl_last_l = -10000,
	bl_last_r = -10000,
	hnd_names_logged = false,
	can_img = (vise.ui ~= nil and type(vise.ui.draw_image) == "function"),

	mdl_slug = "",
	mdl_hash = "",
	logo_cands = {},
	logo_idx = 1,
	logo_path = nil,
	logo_done = true,

	tcs_on = CFG.tcs_default_on,
	tcs_act_until = 0,
	tcs_act = false,
	tcs_mod_veh = nil,
	tcs_last_val = nil,
	tcs_cut = 0.0,
	tcs_slip_deg = 0.0,
	tcs_grip_veh = nil,
	tcs_fric_veh = nil,
	tcs_hnd_veh = nil,
	tcs_hnd_fields = nil,   -- кеш полів handling з VISE
	tcs_hnd_applied = {},   -- список хешів полів, які ми змінили на поточному авто
	tcs_hnd_cnt = 0,
	tcs_hnd_avail = nil,
	tcs_str = "OFF",

	abs_on = CFG.abs_default_on,
	abs_act = false,
	abs_act_until = 0,
	abs_hnd_veh = nil,
	abs_hnd_fields = nil,
	abs_hnd_applied = {},
	abs_hnd_avail = nil,
	abs_hnd_cnt = 0,
	abs_brake_veh = nil,
	abs_fric_val = nil,
	abs_str = CFG.abs_default_on and "ON" or "OFF",

	hl_ok = nil, ls_ok = nil, lf_ok = nil, lfu_ok = nil, rain_ok = nil, tr_mode = nil,
	dbg_hl_ret = -1, dbg_hl = -1, dbg_hl_b2 = -1,
	dbg_ls_ret = -1, dbg_ls = -1, dbg_ls_b2 = -1,
	dbg_ent = "?", dbg_lfu = "?", dbg_lfu_v = 0,
	dbg_lf = "?", dbg_diff = "(F11 w/ blinkers OFF)", dbg_rain = -1.0, dbg_pad = "?", dbg_tr = "?",
	base = nil,
}

do
	if vise.storage and type(vise.storage.get) == "function" then
		local ok, saved = pcall(vise.storage.get, "speed_unit")
		if ok and saved == "mph" then
			ST.use_mph = true
		elseif ok and saved == "kmh" then
			ST.use_mph = false
		end
	end
end

local PROBE = {
	-- У GTA VI 1.0.2.1 реальні оберти двигуна повертає VEHICLE::GET_VEHICLE_ENVEFF_SCALE (rad/s * 9.549296 = RPM)
	rpm = {
		{ name = "VEHICLE::GET_VEHICLE_ENVEFF_SCALE", sig = "h->f32", status = nil },
	},
	eng = { name = "VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING", sig = "h->b", status = nil },
	est_v = { name = "VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED", sig = "h->f32", status = nil },
	gear = { name = "VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_GEARS", sig = "h->i32", status = nil },
	names = {
		{ name = "VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", sig = "u64->str", status = nil },
		{ name = "VEHICLE::GET_MAKE_NAME_FROM_VEHICLE_MODEL",    sig = "u64->str", status = nil },
	},
	ind = {},
	wpr = {},
}

if CFG.indicator_native_override ~= "" then
	table.insert(PROBE.ind, {
		name = CFG.indicator_native_override,
		sig = CFG.indicator_sig_override,
		kind = string.find(CFG.indicator_sig_override, ",i32") and "side" or "mask",
		status = nil,
	})
end
if CFG.wiper_native_override ~= "" then
	table.insert(PROBE.wpr, {
		name = CFG.wiper_native_override,
		sig = CFG.wiper_sig_override,
		kind = string.find(CFG.wiper_sig_override, "i32") and "int" or "bool",
		status = nil,
	})
end

local FONT = {
	label_px = math.max(14, math.floor(CFG.size * 0.075 + 0.5)),
	speed_px = math.max(48, math.floor(CFG.size * 0.345 + 0.5)),
	unit_px  = math.max(12, math.floor(CFG.size * 0.068 + 0.5)),
	path = nil,
	label = nil,
	speed = nil,
	unit = nil,
}

if vise.ui and type(vise.ui.load_font) == "function" then
	for _, fpath in ipairs(CFG.font_candidates) do
		local ok_s, h_spd = pcall(vise.ui.load_font, fpath, FONT.speed_px)
		if ok_s and h_spd ~= nil and h_spd ~= 0 and h_spd ~= false then
			FONT.path = fpath
			FONT.speed = h_spd
			local ok_l, h_lbl = pcall(vise.ui.load_font, fpath, FONT.label_px)
			if ok_l and h_lbl ~= nil and h_lbl ~= 0 and h_lbl ~= false then FONT.label = h_lbl end
			local ok_u, h_unit = pcall(vise.ui.load_font, fpath, FONT.unit_px)
			if ok_u and h_unit ~= nil and h_unit ~= 0 and h_unit ~= false then FONT.unit = h_unit end
			break
		end
	end
end

local GEO = {
	S = CFG.size,
	ox = 0,
	oy = 0,
	cx = CFG.size * 0.48,
	cy = CFG.size * 0.49,
	r_arc = CFG.size * 0.405,
	r_lbl = CFG.size * 0.295,
	r_dot = CFG.size * 0.462,
	arc_th = math.max(3.0, CFG.size * 0.020),
	maj_w = math.max(2.6, CFG.size * 0.015),
	min_w = math.max(1.6, CFG.size * 0.008),
	dot_r = CFG.size * 0.013,
	rpm_s = 135.0,
	rpm_e = 360.0,
	deg_per_k = 225.0 / 8.0,
	arc_pts = {},
	ticks = {},
	f_pts = {},
	f_ticks = {},
	fcx = CFG.size * (0.48 - 0.505),
	fcy = CFG.size * (0.49 + 0.340),
	fr = CFG.size * 0.315,
	fs = 184.0,
	fe = 262.0,
	fsw = 78.0,
	bl_y = CFG.size * (0.49 - 0.142),
	bl_lx = CFG.size * (0.48 - 0.072),
	bl_rx = CFG.size * (0.48 + 0.072),
	bl_sz = CFG.size * 0.082,
	iy = CFG.size * 0.850,
	iy_assist = CFG.size * 0.745,
	isz = CFG.size * 0.066,
	ix_lts = CFG.size * 0.335,
	ix_abs = CFG.size * 0.335,
	ix_tcs = CFG.size * 0.465,
	ix_wpr = CFG.size * 0.465,
	logo_sz = CFG.size * CFG.logo_scale,
}
GEO.fe_x = GEO.fcx + math.cos(math.rad(GEO.fs - 10.0)) * GEO.fr
GEO.fe_y = GEO.fcy + math.sin(math.rad(GEO.fs - 10.0)) * GEO.fr
GEO.ff_x = GEO.fcx + math.cos(math.rad(GEO.fe - 7.0)) * (GEO.fr + GEO.S * 0.068)
GEO.ff_y = GEO.fcy + math.sin(math.rad(GEO.fe - 7.0)) * (GEO.fr + GEO.S * 0.068)
GEO.fi_x = GEO.fcx - GEO.S * 0.115
GEO.fi_y = GEO.fcy + GEO.S * 0.030

for i = 0, 28 do
	local t = i / 28
	local a = math.rad(GEO.fs + GEO.fsw * t)
	table.insert(GEO.f_pts, {
		x = GEO.fcx + math.cos(a) * GEO.fr,
		y = GEO.fcy + math.sin(a) * GEO.fr,
		is_red = (t <= CFG.reserve_fraction + 0.001),
	})
end
for q = 0, 4 do
	local t = q / 4
	local is_maj = (q % 2 == 0)
	local a = math.rad(GEO.fs + GEO.fsw * t)
	local ca, sa = math.cos(a), math.sin(a)
	local ri = is_maj and (GEO.fr - GEO.S * 0.028) or (GEO.fr - GEO.S * 0.017)
	local ro = is_maj and (GEO.fr + GEO.S * 0.024) or (GEO.fr + GEO.S * 0.012)
	table.insert(GEO.f_ticks, {
		x1 = GEO.fcx + ca * ri, y1 = GEO.fcy + sa * ri,
		x2 = GEO.fcx + ca * ro, y2 = GEO.fcy + sa * ro,
		dx = GEO.fcx + ca * (GEO.fr + GEO.S * 0.048),
		dy = GEO.fcy + sa * (GEO.fr + GEO.S * 0.048),
		is_maj = is_maj,
		is_red = (t <= CFG.reserve_fraction + 0.001),
		has_dot = (q == 0 or q == 4),
	})
end

local SEG_MAP = {
	[0] = { true, true, true, true, true, true, false },
	[1] = { false, true, true, false, false, false, false },
	[2] = { true, true, false, true, true, false, true },
	[3] = { true, true, true, true, false, false, true },
	[4] = { false, true, true, false, false, true, true },
	[5] = { true, false, true, true, false, true, true },
	[6] = { true, false, true, true, true, true, true },
	[7] = { true, true, true, false, false, false, false },
	[8] = { true, true, true, true, true, true, true },
	[9] = { true, true, true, true, false, true, true },
}

local FN = {}

function FN.val(name, sig, ...)
	local ok, res = pcall(vise.native.call, name, sig, ...)
	if ok then return res end
	return nil
end

function FN.nonneg(n)
	return type(n) == "number" and n >= 0 and n < math.huge
end

function FN.probe_num(p, arg)
	if p.status == false then return nil end
	local ok, v = pcall(vise.native.call, p.name, p.sig, arg)
	if ok and type(v) == "number" then p.status = true; return v end
	p.status = false
	return nil
end

-- Детектор списку клавіш поворотників: працює з будь-яким VK (стрілки, , / ., кастомні)
-- і рядковими іменами VISE з debounce 120 мс.
function FN.any_key_down(keys)
	for _, k in ipairs(keys) do
		if FN.key_down(k.vk) then return true end
	end
	return false
end

function FN.blinker_list_pressed(keys, stamp_field, now)
	local hit, src = false, nil
	for _, k in ipairs(keys) do
		if ST.has_kd and k.vk ~= 0 then
			local ok, down = pcall(vise.input.is_key_down, k.vk)
			local is_d = (ok and down == true)
			local was_d = (ST.prev_vk[k.vk] == true)
			ST.prev_vk[k.vk] = is_d
			if is_d and not was_d then
				hit = true
				src = src and (src .. "+" .. k.name) or k.name
			end
		end
		if ST.has_jp and k.name ~= nil then
			local ok, jp = pcall(vise.input.just_pressed, k.name)
			if ok and jp == true then
				hit = true
				src = src and (src .. "+" .. k.name .. "_jp") or (k.name .. "_jp")
			end
		end
	end
	if hit then
		local prev_t = ST[stamp_field] or -10000
		if (now - prev_t) < 120 then return false, nil end
		ST[stamp_field] = now
		return true, src
	end
	return false, nil
end
function FN.key_down(vk)
	if not ST.has_kd or vk == 0 then return false end
	local ok, d = pcall(vise.input.is_key_down, vk)
	return ok and d == true
end

-- Надійний детектор натискання: використовує is_key_down(vk) (працює з усіма VK включно з 0xBC/0xBE),
-- а just_pressed(key_name) лише як резерв, щоб уникнути подвійного перемикання.
function FN.key_pressed(vk, fallback_name)
	if ST.has_kd and vk ~= 0 then
		local ok, down = pcall(vise.input.is_key_down, vk)
		local is_d = (ok and down == true)
		local was_d = (ST.prev_vk[vk] == true)
		ST.prev_vk[vk] = is_d
		return is_d and not was_d
	end
	if ST.has_jp and fallback_name ~= nil then
		local ok, jp = pcall(vise.input.just_pressed, fallback_name)
		return ok and jp == true
	end
	return false
end

function FN.pad_down(names)
	if not ST.has_pad then return false end
	for _, n in ipairs(names) do
		local ok, d = pcall(vise.input.pad_is_down, n)
		if ok and d == true then return true end
	end
	return false
end

function FN.read_tank(veh)
	buffer.writef32(BUF.cap, 0, 0)
	buffer.writef32(BUF.lvl, 0, -1)
	local ok = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", veh, BUF.cap, BUF.lvl)
	local cap = buffer.readf32(BUF.cap, 0)
	local lvl = buffer.readf32(BUF.lvl, 0)
	if ok and FN.nonneg(cap) and cap > 0 and FN.nonneg(lvl) then
		return cap, math.min(lvl, cap)
	end
	return nil, nil
end

function FN.call_lights(name, veh)
	buffer.writei32(BUF.b1, 0, -1)
	buffer.writei32(BUF.b2, 0, -1)
	local ok, ret = pcall(vise.native.call, name, "h,buf,buf->u32", veh, BUF.b1, BUF.b2)
	if not ok then return false, nil, -1, -1 end
	return true, ret, buffer.readi32(BUF.b1, 0), buffer.readi32(BUF.b2, 0)
end

function FN.read_traction(veh)
	if ST.tr_mode == "none" then return "?" end
	if ST.tr_mode ~= "2arg" then
		local ok, v = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_WHEEL_TRACTION", "h->f32", veh)
		if ok and type(v) == "number" then ST.tr_mode = "1arg"; return string.format("%.2f", v) end
	end
	local ok2, v2 = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_WHEEL_TRACTION", "h,i32->f32", veh, 0)
	if ok2 and type(v2) == "number" then ST.tr_mode = "2arg"; return string.format("%.2f", v2) end
	ST.tr_mode = "none"
	return "NA"
end

-- Розумна система ПБС / ESP:
--   1) Реальний зацеп шин через VISE live handling (fLowSpeedTractionLossMult=0, підвищення TractionCurve)
--   2) VEHICLE::SET_VEHICLE_FRICTION_OVERRIDE + SET_VEHICLE_REDUCE_GRIP(false)
--   3) Антибукс на старті (виявляє пробуксовку на місці навіть на дуже тюнінгованому авто) + ESP антизанос
function FN.ensure_handling_fields()
	if ST.tcs_hnd_avail ~= nil then return ST.tcs_hnd_avail end
	ST.tcs_hnd_fields = {}
	if not CFG.tcs_use_handling or type(vise.native.resolve) ~= "function" then
		ST.tcs_hnd_avail = false
		return false
	end
	local ok_r, res = pcall(vise.native.resolve, "VISE::_GET_VEHICLE_HANDLING_FIELD_COUNT")
	if not ok_r or res == nil then
		ST.tcs_hnd_avail = false
		return false
	end
	local ok_c, count = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_COUNT", "->i32")
	if not ok_c or type(count) ~= "number" or count <= 0 then
		ST.tcs_hnd_avail = false
		return false
	end

	local name_buf = buffer.create(64)
	local all_names = {}
	for i = 0, math.floor(count) - 1 do
		local ok_h, fhash = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_AT", "i32->u32", i)
		if ok_h and type(fhash) == "number" and fhash ~= 0 then
			local ok_n, written = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_NAME_AT", "i32,buf,i32->i32", i, name_buf, 64)
			if ok_n and type(written) == "number" and written > 0 then
				local fname = buffer.readstring(name_buf, 0, math.min(math.floor(written), 64))
				table.insert(all_names, fname)
				local low = string.lower(fname)
				local mode, mult = nil, nil
				if string.find(low, "lowspeedtractionloss", 1, true) then
					mode, mult = "set", 0.0
				elseif string.find(low, "tractioncurvemax", 1, true) then
					mode, mult = "mul", CFG.tcs_traction_max_m
				elseif string.find(low, "tractioncurvemin", 1, true) then
					mode, mult = "mul", CFG.tcs_traction_min_m
				elseif string.find(low, "tractioncurvelateral", 1, true) then
					mode, mult = "mul", CFG.tcs_traction_lat_m
				elseif string.find(low, "tractionlossmult", 1, true) then
					mode, mult = "mul", CFG.tcs_loss_mult_m
				elseif string.find(low, "initialdriveforce", 1, true) then
					mode, mult = "mul", CFG.tcs_drive_force_m
				elseif string.find(low, "driveinertia", 1, true) then
					mode, mult = "mul", CFG.tcs_inertia_m
				elseif string.find(low, "clutchchangeratescaleupshift", 1, true) then
					mode, mult = "mul", CFG.tcs_upshift_m
				end
				if mode ~= nil then
					table.insert(ST.tcs_hnd_fields, { hash = fhash, name = fname, mode = mode, mult = mult })
				end
			end
		end
	end

	ST.tcs_hnd_avail = (#ST.tcs_hnd_fields > 0)
	if type(vise.log) == "function" then
		pcall(vise.log, string.format("[orange_speedometer] TCS handling fields found: %d/%d", #ST.tcs_hnd_fields, math.floor(count)))
		if not ST.hnd_names_logged and #all_names > 0 then
			ST.hnd_names_logged = true
			pcall(vise.log, "[orange_speedometer] VISE handling fields: " .. table.concat(all_names, ", "))
		end
	end
	return ST.tcs_hnd_avail
end

function FN.apply_tcs_handling(veh)
	if ST.tcs_hnd_veh == veh then return end
	FN.restore_tcs_handling()
	if not FN.ensure_handling_fields() then return end

	local applied = {}
	for _, f in ipairs(ST.tcs_hnd_fields) do
		local ok_g, found, cur = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_F32", "h,u32->b,f32", veh, f.hash)
		if ok_g and found == true and type(cur) == "number" then
			local target = (f.mode == "set") and f.mult or (cur * f.mult)
			local ok_s, did = pcall(vise.native.call, "VISE::_SET_VEHICLE_HANDLING_F32", "h,u32,f32->b", veh, f.hash, target)
			if ok_s and did == true then
				table.insert(applied, f.hash)
				if type(vise.log) == "function" then
					pcall(vise.log, string.format("[orange_speedometer] TCS set %s: %.3f -> %.3f", f.name, cur, target))
				end
			end
		end
	end
	ST.tcs_hnd_veh = veh
	ST.tcs_hnd_applied = applied
	ST.tcs_hnd_cnt = #applied
end

function FN.restore_tcs_handling()
	if ST.tcs_hnd_veh ~= nil and #ST.tcs_hnd_applied > 0 then
		for _, fhash in ipairs(ST.tcs_hnd_applied) do
			pcall(vise.native.call, "VISE::_RESET_VEHICLE_HANDLING_FIELD", "h,u32->b", ST.tcs_hnd_veh, fhash)
		end
	end
	ST.tcs_hnd_veh = nil
	ST.tcs_hnd_applied = {}
	ST.tcs_hnd_cnt = 0
end

function FN.sync_friction(veh)
	if veh == nil then return end
	local want = 1.0
	if ST.abs_act and ST.abs_on then
		want = math.max(want, CFG.abs_friction_val)
	elseif ST.tcs_on then
		want = math.max(want, CFG.tcs_friction_val)
	end
	if ST.tcs_fric_veh ~= veh or ST.abs_fric_val ~= want then
		local ok = pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FRICTION_OVERRIDE", "h,f32->", veh, want)
		if ok then
			ST.tcs_fric_veh = (want > 1.0) and veh or nil
			ST.abs_fric_val = (want > 1.0) and want or nil
		end
	end
end

function FN.restore_tcs(veh)
	FN.restore_tcs_handling()
	if veh ~= nil then
		if ST.tcs_mod_veh == veh then
			pcall(vise.native.call, "VEHICLE::MODIFY_VEHICLE_TOP_SPEED", "h,f32->", veh, 0.0)
		end
		if ST.tcs_fric_veh == veh and not (ST.abs_on and ST.abs_act) then
			pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FRICTION_OVERRIDE", "h,f32->", veh, 1.0)
			ST.tcs_fric_veh = nil
			ST.abs_fric_val = nil
		end
	end
	ST.tcs_mod_veh = nil
	ST.tcs_last_val = nil
	ST.tcs_grip_veh = nil
	ST.tcs_cut = 0.0
	ST.tcs_slip_deg = 0.0
end

function FN.ensure_abs_handling_fields()
	if ST.abs_hnd_avail ~= nil then return ST.abs_hnd_avail end
	ST.abs_hnd_fields = {}
	if not CFG.abs_use_handling or type(vise.native.resolve) ~= "function" then
		ST.abs_hnd_avail = false
		return false
	end
	local ok_r, res = pcall(vise.native.resolve, "VISE::_GET_VEHICLE_HANDLING_FIELD_COUNT")
	if not ok_r or res == nil then
		ST.abs_hnd_avail = false
		return false
	end
	local ok_c, count = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_COUNT", "->i32")
	if not ok_c or type(count) ~= "number" or count <= 0 then
		ST.abs_hnd_avail = false
		return false
	end
	local name_buf = buffer.create(64)
	local all_names = {}
	for i = 0, math.floor(count) - 1 do
		local ok_h, fhash = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_AT", "i32->u32", i)
		if ok_h and type(fhash) == "number" and fhash ~= 0 then
			local ok_n, written = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_FIELD_NAME_AT", "i32,buf,i32->i32", i, name_buf, 64)
			if ok_n and type(written) == "number" and written > 0 then
				local fname = buffer.readstring(name_buf, 0, math.min(math.floor(written), 64))
				table.insert(all_names, fname)
				local low = string.lower(fname)
				if string.find(low, "brakeforce", 1, true) and not string.find(low, "handbrake", 1, true) then
					table.insert(ST.abs_hnd_fields, { hash = fhash, name = fname, mult = CFG.abs_brake_force_m })
				end
			end
		end
	end
	ST.abs_hnd_avail = (#ST.abs_hnd_fields > 0)
	if type(vise.log) == "function" then
		pcall(vise.log, string.format("[orange_speedometer] ABS handling fields found: %d", #ST.abs_hnd_fields))
	end
	return ST.abs_hnd_avail
end

function FN.apply_abs_handling(veh)
	if ST.abs_hnd_veh == veh then return end
	FN.restore_abs_handling()
	if not FN.ensure_abs_handling_fields() then return end
	local applied = {}
	for _, f in ipairs(ST.abs_hnd_fields) do
		local ok_g, found, cur = pcall(vise.native.call, "VISE::_GET_VEHICLE_HANDLING_F32", "h,u32->b,f32", veh, f.hash)
		if ok_g and found == true and type(cur) == "number" then
			local target = cur * f.mult
			local ok_s, did = pcall(vise.native.call, "VISE::_SET_VEHICLE_HANDLING_F32", "h,u32,f32->b", veh, f.hash, target)
			if ok_s and did == true then
				table.insert(applied, f.hash)
				if type(vise.log) == "function" then
					pcall(vise.log, string.format("[orange_speedometer] ABS set %s: %.3f -> %.3f", f.name, cur, target))
				end
			end
		end
	end
	ST.abs_hnd_veh = veh
	ST.abs_hnd_applied = applied
	ST.abs_hnd_cnt = #applied
end

function FN.restore_abs_handling()
	if ST.abs_hnd_veh ~= nil and #ST.abs_hnd_applied > 0 then
		for _, fhash in ipairs(ST.abs_hnd_applied) do
			pcall(vise.native.call, "VISE::_RESET_VEHICLE_HANDLING_FIELD", "h,u32->b", ST.abs_hnd_veh, fhash)
		end
	end
	ST.abs_hnd_veh = nil
	ST.abs_hnd_applied = {}
	ST.abs_hnd_cnt = 0
end

function FN.restore_abs(veh)
	FN.restore_abs_handling()
	if veh ~= nil then
		if ST.abs_brake_veh == veh then
			pcall(vise.native.call, "VEHICLE::SET_VEHICLE_BRAKE", "h,f32->", veh, 0.0)
		end
		if ST.tcs_fric_veh == veh and not ST.tcs_on then
			pcall(vise.native.call, "VEHICLE::SET_VEHICLE_FRICTION_OVERRIDE", "h,f32->", veh, 1.0)
			ST.tcs_fric_veh = nil
			ST.abs_fric_val = nil
		elseif ST.tcs_on and ST.tcs_fric_veh == veh then
			FN.sync_friction(veh)
		end
	end
	ST.abs_brake_veh = nil
	ST.abs_act = false
	ST.abs_act_until = 0
end

function FN.reset_abs(veh)
	FN.restore_abs(veh)
	ST.abs_str = ST.abs_on and "ON" or "OFF"
end

function FN.update_abs(veh, spd_kmh, accel_mps2, sdt, now)
	if not ST.abs_on then
		if ST.abs_hnd_veh ~= nil or ST.abs_brake_veh ~= nil or ST.abs_act then
			FN.restore_abs(ST.abs_hnd_veh or ST.abs_brake_veh or veh)
		end
		ST.abs_str = "OFF"
		return
	end

	-- Зменшуємо надмірний fBrakeForce, щоб шини не блокувались миттєво у скрип
	if CFG.abs_use_handling and ST.abs_hnd_veh ~= veh then
		FN.apply_abs_handling(veh)
	end

	local braking   = FN.key_down(CFG.tcs_brake_vk) -- S
	local throttle  = FN.key_down(CFG.tcs_throttle_vk) -- W (ігноруємо при W+S бернауті!)
	local handbrake = FN.key_down(0x20) -- Space (ручник — НЕ чіпаємо!)
	local on_wheels = (FN.val("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", veh) ~= false)
	local hb_native = (FN.val("VEHICLE::_IS_VEHICLE_HANDBRAKE_ON", "h->b", veh) == true)

	local abs_working = false
	if braking and not throttle and not handbrake and not hb_native and on_wheels and spd_kmh >= CFG.abs_min_speed_kmh then
		local ok_f, fx, fy = pcall(vise.native.call, "ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
		local ok_v, vx, vy, vz = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", veh, false)
		if ok_f and ok_v and type(fx) == "number" and type(fy) == "number" and type(vx) == "number" and type(vy) == "number" then
			local hlen = math.sqrt(fx * fx + fy * fy)
			if hlen > 0.001 then
				local hx, hy = fx / hlen, fy / hlen
				local rx, ry = hy, -hx
				local fwd_spd = vx * hx + vy * hy
				local lat_spd = vx * rx + vy * ry

				-- Активуємо ABS лише коли машина рухається ВПЕРЕД (не заважає задньому ходу)
				if fwd_spd > 1.2 then
					abs_working = true
					ST.abs_act = true
					ST.abs_act_until = now + CFG.abs_active_hold_ms

					-- 1. Прибираємо reduced grip і піднімаємо тертя шин під час гальмування
					pcall(vise.native.call, "VEHICLE::SET_VEHICLE_REDUCE_GRIP", "h,b->", veh, false)
					FN.sync_friction(veh)

					-- 2. Модуляція гальма (імпульси ~14 Гц, як реальна гідравліка ABS, без глухого блокування)
					local pulse = 0.72 + 0.22 * math.sin(ST.pulse_t * CFG.abs_pulse_hz * math.pi * 2.0)
					local ok_b = pcall(vise.native.call, "VEHICLE::SET_VEHICLE_BRAKE", "h,f32->", veh, pulse)
					if ok_b then ST.abs_brake_veh = veh end

					-- 3. Пряме стабільне гальмування: сильно гасимо занос + рівномірна зупинка без ковзання
					local collided = (FN.val("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", veh) == true)
					local new_lat = lat_spd * math.exp(-CFG.abs_lat_damp * sdt)
					local new_fwd = fwd_spd
					if not collided then
						local cur_decel = math.max(0.0, -accel_mps2)
						if cur_decel < CFG.abs_target_decel then
							local extra_drop = math.min((CFG.abs_target_decel - cur_decel) * sdt, 0.55)
							new_fwd = math.max(0.0, fwd_spd - extra_drop)
						end
					end

					local nvx = hx * new_fwd + rx * new_lat
					local nvy = hy * new_fwd + ry * new_lat
					pcall(vise.native.call, "ENTITY::SET_ENTITY_VELOCITY", "h,v3->", veh, nvx, nvy, vz or 0.0)
				end
			end
		end
	end

	if not abs_working then
		if ST.abs_brake_veh == veh then
			pcall(vise.native.call, "VEHICLE::SET_VEHICLE_BRAKE", "h,f32->", veh, 0.0)
			ST.abs_brake_veh = nil
		end
		ST.abs_act = (now < ST.abs_act_until)
		if not ST.abs_act then
			FN.sync_friction(veh)
		end
	end

	ST.abs_str = string.format("%s(hnd=%d)", ST.abs_act and "ACT" or "ON", ST.abs_hnd_cnt)
end

function FN.reset_tcs(veh)
	FN.restore_tcs(veh)
	ST.tcs_act_until = 0
	ST.tcs_act = false
	ST.tcs_str = ST.tcs_on and "ON" or "OFF"
end

function FN.update_tcs(veh, spd_kmh, accel_mps2, sdt, now)
	if not ST.tcs_on then
		if ST.tcs_mod_veh ~= nil or ST.tcs_grip_veh ~= nil or ST.tcs_fric_veh ~= nil or ST.tcs_hnd_veh ~= nil then
			FN.restore_tcs(ST.tcs_mod_veh or ST.tcs_fric_veh or ST.tcs_grip_veh)
		end
		ST.tcs_act = false
		ST.tcs_slip_deg = 0.0
		ST.tcs_str = "OFF"
		return
	end

	-- Шар 1: Реальний зацеп через VISE live handling
	if CFG.tcs_use_handling and ST.tcs_hnd_veh ~= veh then
		FN.apply_tcs_handling(veh)
	end

	-- Шар 2: Відключаємо reduced grip і піднімаємо тертя шин
	if ST.tcs_grip_veh ~= veh then
		pcall(vise.native.call, "VEHICLE::SET_VEHICLE_REDUCE_GRIP", "h,b->", veh, false)
		ST.tcs_grip_veh = veh
	end
	if ST.tcs_fric_veh ~= veh then
		FN.sync_friction(veh)
	end

	local on_wheels  = (FN.val("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", veh) ~= false)
	local in_burnout = (FN.val("VEHICLE::IS_VEHICLE_IN_BURNOUT", "h->b", veh) == true)
	local throttle   = FN.key_down(CFG.tcs_throttle_vk)
	local braking    = FN.key_down(CFG.tcs_brake_vk)
	local handbrake  = FN.key_down(0x20) -- Space

	local slipping   = false
	local slip_deg   = 0.0
	local target_cut = 0.0

	local ok_f, fx, fy = pcall(vise.native.call, "ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
	local ok_v, vx, vy, vz = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", veh, false)
	local has_vec = (ok_f and ok_v and type(fx) == "number" and type(fy) == "number" and type(vx) == "number" and type(vy) == "number")
	local hx, hy, rx, ry, fwd_spd, lat_spd = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
	if has_vec then
		local hlen = math.sqrt(fx * fx + fy * fy)
		if hlen > 0.001 then
			hx, hy = fx / hlen, fy / hlen
			rx, ry = hy, -hx
			fwd_spd = vx * hx + vy * hy
			lat_spd = vx * rx + vy * ry
		else
			has_vec = false
		end
	end

	local vel_dirty = false
	local nvx, nvy = vx or 0.0, vy or 0.0

	-- Шар 3A: Антибукс на старті + ECU-приборкання обертів (коли газ W затиснутий, колеса на землі)
	local spinning_launch = false
	local rpm_lim = ST.prof.red_k * CFG.tcs_rpm_limit_frac
	local rpm_high = (ST.rpm_src == "native" and ST.rpm_tgt >= rpm_lim)
	if on_wheels and throttle and not braking and not handbrake and spd_kmh < CFG.tcs_launch_max_kmh then
		local slow_gain = (accel_mps2 < CFG.tcs_launch_min_acc)
		if in_burnout or rpm_high then
			-- М'який ECU-зріз тяги, щоб двигун не ревів у відсічці на старті
			local over = (ST.rpm_src == "native")
				and math.min(1.0, math.max(0.0, (ST.rpm_tgt - rpm_lim) / math.max(0.5, ST.prof.red_k - rpm_lim)))
				or 1.0
			local rpm_cut = CFG.tcs_rpm_cut_pct * (0.45 + 0.55 * over)
			if rpm_cut < target_cut then target_cut = rpm_cut end
		end
		if in_burnout or (slow_gain and (rpm_high or spd_kmh < 45.0)) then
			spinning_launch = true
			slipping = true
			if in_burnout then
				pcall(vise.native.call, "VEHICLE::SET_VEHICLE_BURNOUT", "h,b->", veh, false)
			end
			if CFG.tcs_launch_assist and has_vec and fwd_spd >= -0.2 then
				-- Перевіряємо, щоб не штовхати машину в стіну
				local collided = (FN.val("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", veh) == true)
				if not collided or spd_kmh > 3.0 then
					local need_acc = math.max(0.0, CFG.tcs_launch_tgt_acc - math.max(0.0, accel_mps2))
					local boost = math.min(need_acc * sdt, 0.45)
					if boost > 0.0 then
						local next_fwd = math.min(CFG.tcs_launch_max_kmh / 3.6, math.max(0.0, fwd_spd) + boost)
						nvx = hx * next_fwd + rx * lat_spd
						nvy = hy * next_fwd + ry * lat_spd
						fwd_spd = next_fwd
						vel_dirty = true
					end
				end
			end
		end
	end

	-- Шар 3B: ESP (антизанос) — гасіння бокової швидкості та м'який зріз тяги лише при реальному заносі
	if on_wheels and has_vec and spd_kmh >= CFG.tcs_min_speed_kmh and fwd_spd > 2.5 then
		slip_deg = math.deg(math.abs(math.atan2(lat_spd, fwd_spd)))
		if slip_deg > CFG.tcs_slip_angle_deg then
			slipping = true
			local sev = math.min(1.0, (slip_deg - CFG.tcs_slip_angle_deg) / 14.0)
			if not spinning_launch then
				local skid_cut = CFG.tcs_max_power_cut * (0.35 + 0.65 * sev)
				if skid_cut < target_cut then target_cut = skid_cut end
			end
			local damp = math.exp(-CFG.tcs_lat_damp * (0.45 + 0.55 * sev) * sdt)
			local new_lat = lat_spd * damp
			nvx = hx * fwd_spd + rx * new_lat
			nvy = hy * fwd_spd + ry * new_lat
			vel_dirty = true
		end
	end

	if vel_dirty then
		pcall(vise.native.call, "ENTITY::SET_ENTITY_VELOCITY", "h,v3->", veh, nvx, nvy, vz or 0.0)
	end

	ST.tcs_slip_deg = slip_deg
	if slipping then
		ST.tcs_act_until = now + CFG.tcs_active_hold_ms
	end

	-- Зріз тяги застосовуємо при боковому заносі або перегазовці / бернауті на старті
	local rate = (target_cut < ST.tcs_cut) and CFG.tcs_cut_attack or CFG.tcs_cut_release
	ST.tcs_cut = ST.tcs_cut + (target_cut - ST.tcs_cut) * math.min(1.0, sdt * rate)
	if math.abs(ST.tcs_cut) < 0.5 and target_cut == 0.0 then ST.tcs_cut = 0.0 end

	local need_apply = (ST.tcs_mod_veh ~= veh)
		or (ST.tcs_last_val == nil)
		or (math.abs(ST.tcs_cut - ST.tcs_last_val) >= 1.0)
		or (ST.tcs_cut == 0.0 and ST.tcs_last_val ~= 0.0)

	if need_apply then
		local ok = pcall(vise.native.call, "VEHICLE::MODIFY_VEHICLE_TOP_SPEED", "h,f32->", veh, ST.tcs_cut)
		if ok then
			ST.tcs_mod_veh = veh
			ST.tcs_last_val = ST.tcs_cut
		end
	end

	ST.tcs_act = (now < ST.tcs_act_until) or slipping or (ST.tcs_cut <= -2.0)
	ST.tcs_str = string.format("%s(hnd=%d,cut=%.0f%%,%.1fd)", ST.tcs_act and "ACT" or "ON", ST.tcs_hnd_cnt, ST.tcs_cut, slip_deg)
end

function FN.slug(s)
	if type(s) ~= "string" then return "" end
	local low = string.lower(s)
	low = string.gsub(low, "[^%w]+", "_")
	low = string.gsub(low, "^_+", "")
	low = string.gsub(low, "_+$", "")
	return low
end

function FN.fmt_hash(m)
	if m == nil then return "" end
	if type(m) == "string" then return string.lower(m) end
	if type(m) == "number" then return string.format("0x%x", m) end
	return string.lower(tostring(m))
end

function FN.read_model_slug(m)
	if m == nil then return "" end
	for _, p in ipairs(PROBE.names) do
		if p.status ~= false then
			local ok, raw = pcall(vise.native.call, p.name, p.sig, m)
			if ok and type(raw) == "string" and #raw > 0 and raw ~= "CARNOTFOUND" then
				p.status = true
				local sl = FN.slug(raw)
				if #sl > 0 then return sl end
			elseif not ok then
				p.status = false
			end
		end
	end
	return ""
end

function FN.build_logos(slug, hash, vtype)
	local list, seen = {}, {}
	local function add(p)
		if type(p) ~= "string" or #p == 0 or seen[p] then return end
		seen[p] = true
		table.insert(list, p)
	end
	local function add_dir(f)
		if type(f) ~= "string" or #f == 0 then return end
		if string.find(f, "/") or string.find(f, "\\") then add(f) else add(CFG.logo_dir .. "/" .. f) end
	end
	if #slug > 0 and CFG.logo_map[slug] then add_dir(CFG.logo_map[slug]) end
	if #hash > 0 and CFG.logo_map[hash] then add_dir(CFG.logo_map[hash]) end
	if #slug > 0 then add_dir(slug .. ".png") end
	if #hash > 0 then add_dir(hash .. ".png") end
	if #vtype > 0 then add_dir(vtype .. ".png") end
	add_dir("default.png")
	ST.logo_cands = list
	ST.logo_idx = 1
	ST.logo_path = nil
	ST.logo_done = (#list == 0)
end

function FN.reset_ind()
	ST.syn_l, ST.syn_r = false, false
	ST.kb_la, ST.kb_ra, ST.kb_any_at, ST.pre_both = -10000, -10000, -10000, false
	ST.pl_was, ST.pr_was, ST.pl_pend = false, false, false
end

function FN.update_blinkers(now, pL, pR, srcL, srcR)
	local q_held = FN.key_down(CFG.kb_veh_menu_vk)
	if CFG.sync_native_blinkers and (pL or pR) and not q_held then
		ST.kb_any_at = now
		ST.pl_pend = false -- не даємо дзеркальному D-pad двічі перемкнути той самий поворотник
		local lH = FN.any_key_down(CFG.kb_ind_left_keys)
		local rH = FN.any_key_down(CFG.kb_ind_right_keys)
		local pBoth = ST.syn_l and ST.syn_r
		if pL and pR then
			ST.syn_l, ST.syn_r = not pBoth, not pBoth
			ST.kb_la, ST.kb_ra = -10000, -10000
		elseif pL then
			if rH or (now - ST.kb_ra <= CFG.hazard_chord_ms) then
				ST.syn_l, ST.syn_r = not ST.pre_both, not ST.pre_both
				ST.kb_la, ST.kb_ra = -10000, -10000
			else
				ST.pre_both = pBoth
				ST.kb_la = now
				ST.syn_l = not (ST.syn_l and not ST.syn_r)
				ST.syn_r = false
			end
		elseif pR then
			if lH or (now - ST.kb_la <= CFG.hazard_chord_ms) then
				ST.syn_l, ST.syn_r = not ST.pre_both, not ST.pre_both
				ST.kb_la, ST.kb_ra = -10000, -10000
			else
				ST.pre_both = pBoth
				ST.kb_ra = now
				ST.syn_r = not (ST.syn_r and not ST.syn_l)
				ST.syn_l = false
			end
		end
		if type(vise.log) == "function" then
			pcall(vise.log, string.format("[orange_speedometer] blinker pL=%s(%s) pR=%s(%s) -> L=%s R=%s",
				tostring(pL), tostring(srcL or "-"), tostring(pR), tostring(srcR or "-"),
				tostring(ST.syn_l), tostring(ST.syn_r)))
		end
	elseif (pL or pR) and q_held and type(vise.log) == "function" then
		pcall(vise.log, "[orange_speedometer] blinker ignored because Q (kb_veh_menu_vk) is held")
	end

	-- Підтримка геймпада (ігнорується 600 мс після натискання клавіші на клавіатурі, щоб не було подвійного кліку)
	if CFG.sync_native_dpad and ST.has_pad and (now - ST.kb_any_at > 600) then
		local ld = FN.pad_down({ "DPAD_LEFT", "dpad_left" })
		if ld and not ST.pl_was then
			ST.pl_at = now
		elseif (not ld) and ST.pl_was and (now - ST.pl_at < CFG.dpad_hold_ms) then
			if ST.pl_pend and (now - ST.pl_pat <= CFG.dpad_double_ms) then
				ST.pl_pend = false
			else
				ST.pl_pend = true
				ST.pl_pat = now
			end
		end
		ST.pl_was = ld
		if ST.pl_pend and (now - ST.pl_pat >= CFG.dpad_double_ms) then
			ST.pl_pend = false
			ST.syn_l = not (ST.syn_l and not ST.syn_r)
			ST.syn_r = false
		end

		local rd = FN.pad_down({ "DPAD_RIGHT", "dpad_right" })
		if rd and not ST.pr_was then
			ST.pr_at = now
		elseif (not rd) and ST.pr_was and (now - ST.pr_at < CFG.dpad_hold_ms) then
			ST.syn_r = not (ST.syn_r and not ST.syn_l)
			ST.syn_l = false
		end
		ST.pr_was = rd
	end
end

function FN.read_flag(veh, idx)
	if idx < 0 or ST.lf_ok == false then return false end
	local ok, v = pcall(vise.native.call, "VEHICLE::_GET_LIGHTS_FLAG", "h,i32->b", veh, idx)
	if ok and type(v) == "boolean" then ST.lf_ok = true; return v end
	ST.lf_ok = false
	return false
end

function FN.scan_flags(veh, cap)
	if ST.has_pad_bg then
		local ok, bn = pcall(vise.input.pad_backend)
		ST.dbg_pad = (ok and type(bn) == "string") and bn or "none"
	else
		ST.dbg_pad = "no_api"
	end
	if ST.lfu_ok ~= false then
		local ok, m = pcall(vise.native.call, "VEHICLE::_GET_LIGHTS_FLAG", "h->u32", veh)
		if ok and type(m) == "number" then
			ST.lfu_ok = true; ST.dbg_lfu_v = m; ST.dbg_lfu = string.format("0x%X", m)
		else
			ST.lfu_ok = false; ST.dbg_lfu_v = 0; ST.dbg_lfu = "ERR"
		end
	end
	local cur, act = {}, {}
	if ST.lf_ok ~= false then
		for i = 0, 63 do
			local ok, v = pcall(vise.native.call, "VEHICLE::_GET_LIGHTS_FLAG", "h,i32->b", veh, i)
			if not ok or type(v) ~= "boolean" then ST.lf_ok = false; ST.dbg_lf = "NA"; break end
			ST.lf_ok = true
			cur[i] = v
			if v then table.insert(act, tostring(i)) end
		end
		if ST.lf_ok then ST.dbg_lf = "[" .. table.concat(act, ",") .. "]" end
	end
	if cap then
		ST.base = { hl = ST.dbg_hl, ls = ST.dbg_ls, ent = ST.dbg_ent, lfu = ST.dbg_lfu_v, flags = cur }
		ST.dbg_diff = "SAVED (toggle blinker!)"
	elseif ST.base ~= nil then
		local d = {}
		if ST.dbg_hl ~= ST.base.hl then table.insert(d, string.format("hl:%d->%d", ST.base.hl, ST.dbg_hl)) end
		if ST.dbg_ls ~= ST.base.ls then table.insert(d, string.format("ls:%d->%d", ST.base.ls, ST.dbg_ls)) end
		if ST.dbg_ent ~= ST.base.ent then table.insert(d, string.format("ent:%s->%s", ST.base.ent, ST.dbg_ent)) end
		if ST.dbg_lfu_v ~= ST.base.lfu then table.insert(d, string.format("lfu:0x%X->0x%X", ST.base.lfu, ST.dbg_lfu_v)) end
		if ST.lf_ok then
			for i = 0, 63 do
				if cur[i] ~= ST.base.flags[i] then table.insert(d, string.format("f%d:%s", i, cur[i] and "1" or "0")) end
			end
		end
		ST.dbg_diff = #d > 0 and table.concat(d, " ") or "NO CHANGE"
	end
end

function FN.read_lights(veh, now, do_scan, cap)
	if ST.evt_la and now - ST.evt_la <= 600 then return ST.evt_ll, ST.evt_lh, "event" end
	local low, high, src = false, false, "off"
	local got_hl, got_ls = false, false
	local hl_low, hl_high = false, false
	local ls_low, ls_high = false, false

	-- 1) VEHICLE::_GET_HEADLIGHT_STATE (не дозволяємо другому нативу затирати перший)
	if ST.hl_ok ~= false then
		local ok, ret, b1, b2 = FN.call_lights("VEHICLE::_GET_HEADLIGHT_STATE", veh)
		if ok then
			ST.hl_ok = true
			ST.dbg_hl_ret = (type(ret) == "number") and ret or -1
			ST.dbg_hl = b1
			ST.dbg_hl_b2 = b2
			if (b1 == 0 or b1 == 1) and (b2 == 0 or b2 == 1) then
				got_hl = true
				hl_low = (b1 == 1)
				hl_high = (b2 == 1)
			elseif type(ret) == "number" and ret >= 0 and ret <= 0x0F then
				got_hl = true
				hl_low = (ret >= CFG.headlight_low_min)
				hl_high = (ret >= CFG.headlight_high_min)
			end
		else
			ST.hl_ok = false
			ST.dbg_hl = -2
		end
	end

	-- 2) VEHICLE::_GET_LIGHTS_STATE (b1 = lightsOn, b2 = highbeamsOn)
	if ST.ls_ok ~= false then
		local ok, ret, b1, b2 = FN.call_lights("VEHICLE::_GET_LIGHTS_STATE", veh)
		if ok then
			ST.ls_ok = true
			ST.dbg_ls_ret = (type(ret) == "number") and ret or -1
			ST.dbg_ls = b1
			ST.dbg_ls_b2 = b2
			if (b1 == 0 or b1 == 1) and (b2 == 0 or b2 == 1) then
				got_ls = true
				ls_low = (b1 == 1)
				ls_high = (b2 == 1)
			elseif type(ret) == "number" and ret >= 0 and ret <= 0x0F then
				got_ls = true
				ls_low = (ret >= CFG.headlight_low_min)
				ls_high = (ret >= CFG.headlight_high_min)
			end
		else
			ST.ls_ok = false
			ST.dbg_ls = -2
		end
	end

	-- Пріоритет: _GET_LIGHTS_STATE (окремі прапорці ближнє/дальнє), без хибного _GET_ARE_ANY_ENTITY_LIGHTS_ON
	if got_ls then
		low, high, src = ls_low, ls_high, "ls"
		if got_hl and not high and hl_high then high = true; src = "ls+hl" end
	elseif got_hl then
		low, high, src = hl_low, hl_high, "hl"
	end

	if CFG.flag_lights_low >= 0 then low = FN.read_flag(veh, CFG.flag_lights_low); src = "FLAG" end
	if CFG.flag_lights_high >= 0 then high = FN.read_flag(veh, CFG.flag_lights_high); src = "FLAG" end
	if do_scan or cap then FN.scan_flags(veh, cap) end
	return low, high, src
end

function FN.read_ind(veh, now)
	if ST.evt_ia and now - ST.evt_ia <= 600 then
		return ST.evt_il, ST.evt_ir, (ST.evt_il and 1 or 0) + (ST.evt_ir and 2 or 0), "event"
	end
	if CFG.flag_ind_left >= 0 or CFG.flag_ind_right >= 0 then
		local l, r = FN.read_flag(veh, CFG.flag_ind_left), FN.read_flag(veh, CFG.flag_ind_right)
		return l, r, (l and 1 or 0) + (r and 2 or 0), "FLAG"
	end
	for _, p in ipairs(PROBE.ind) do
		if p.status ~= false then
			if p.kind == "mask" then
				local ok, v = pcall(vise.native.call, p.name, p.sig, veh)
				if ok and type(v) == "number" then
					p.status = true; local m = math.floor(v) % 4
					return (m == 1 or m == 3), (m == 2 or m == 3), m, "native"
				else p.status = false end
			else
				local okL, l = pcall(vise.native.call, p.name, p.sig, veh, 0)
				local okR, r = pcall(vise.native.call, p.name, p.sig, veh, 1)
				if okL and okR and type(l) == "boolean" and type(r) == "boolean" then
					p.status = true; return l, r, (l and 1 or 0) + (r and 2 or 0), "native"
				else p.status = false end
			end
		end
	end
	if CFG.sync_native_blinkers or CFG.sync_native_dpad then
		return ST.syn_l, ST.syn_r, (ST.syn_l and 1 or 0) + (ST.syn_r and 2 or 0), "sync"
	end
	return false, false, 0, "NO_NAT"
end

function FN.read_wpr(veh, now)
	if ST.evt_wa and now - ST.evt_wa <= 600 then return ST.evt_wo, "event" end
	if CFG.flag_wiper >= 0 then return FN.read_flag(veh, CFG.flag_wiper), "FLAG" end
	for _, p in ipairs(PROBE.wpr) do
		if p.status ~= false then
			local ok, v = pcall(vise.native.call, p.name, p.sig, veh)
			if p.kind == "bool" and ok and type(v) == "boolean" then p.status = true; return v, "native"
			elseif p.kind == "int" and ok and type(v) == "number" then p.status = true; return v > 0, "native"
			else p.status = false end
		end
	end
	if CFG.wipers_from_rain and ST.dbg_rain >= CFG.wipers_rain_threshold then return true, "rain" end
	return false, "NO_NAT"
end

function FN.build_profile(veh, model, vclass, vtype)
	local cp = CFG.class_profiles[vclass]
	local is_bike = (vtype == "bike") or (vclass == 8)
	local is_quad = (vtype == "quad")
	local max_k = cp and cp.max_k or (is_bike and 12 or (is_quad and 9 or 8))
	local red_k = cp and cp.red_k or (is_bike and 10.0 or (is_quad and 7.5 or 6.0))
	local step  = cp and cp.label_step or (is_bike and 2 or 1)
	local idle  = cp and cp.idle_k or (is_bike and 1.20 or 0.85)
	local gears = cp and cp.gears or 6
	local vmax  = cp and cp.vmax_kmh or (is_bike and 225 or 200)
	local src   = cp and "class" or "type"

	local est = FN.probe_num(PROBE.est_v, veh)
	local hg = FN.probe_num(PROBE.gear, veh)
	if hg ~= nil and hg >= 3 and hg <= 8 then gears = math.floor(hg + 0.5) end

	if est ~= nil and est > 12.0 then
		local ek = est * 3.6
		if ek >= 60.0 and ek <= 450.0 then
			vmax = ek; src = "stats"
			if is_bike then
				if ek < 145 then max_k, red_k, step, idle = 8, 6.5, 1, 1.00
				elseif ek < 195 then max_k, red_k, step, idle = 10, 8.5, 1, 1.15
				elseif ek < 235 then max_k, red_k, step, idle = 12, 10.0, 2, 1.25
				else max_k, red_k, step, idle = 14, 12.0, 2, 1.35 end
			else
				if ek < 130 then max_k, red_k, step, idle = 5, 4.0, 1, 0.65
				elseif ek < 165 then max_k, red_k, step, idle = 6, 4.8, 1, 0.72
				elseif ek < 200 then max_k, red_k, step, idle = 7, 5.6, 1, 0.80
				elseif ek < 235 then max_k, red_k, step, idle = 8, 6.5, 1, 0.88
				elseif ek < 268 then max_k, red_k, step, idle = 9, 7.5, 1, 0.95
				else max_k, red_k, step, idle = 10, 8.5, 1, 1.05 end
			end
			if hg ~= nil and hg >= 7 and max_k >= 8 and max_k <= 9 then max_k = max_k + 1; red_k = max_k - 1.5 end
		end
	end
	red_k = math.max(max_k * 0.65, math.min(max_k - 0.5, red_k))
	return { max_k = max_k, red_k = red_k, label_step = step, idle_k = idle, gears = gears, vmax_kmh = vmax, accel = 0.0, source = src }
end

function FN.rebuild_geo(prof)
	local max_k = math.max(4, prof.max_k)
	local red_k = math.max(1.0, math.min(max_k - 0.5, prof.red_k))
	local mstep = prof.label_step >= 2 and 2 or 1
	local sstep = mstep * 0.5
	GEO.deg_per_k = (GEO.rpm_e - GEO.rpm_s) / max_k
	local red_deg = GEO.rpm_s + red_k * GEO.deg_per_k

	GEO.arc_pts = {}
	for i = 0, 80 do
		local deg = (GEO.rpm_s - 4.0) + ((GEO.rpm_e + 4.0) - (GEO.rpm_s - 4.0)) * (i / 80)
		local a = math.rad(deg)
		table.insert(GEO.arc_pts, { x = GEO.cx + math.cos(a) * GEO.r_arc, y = GEO.cy + math.sin(a) * GEO.r_arc, is_red = (deg >= red_deg - 0.05) })
	end
	GEO.ticks = {}
	local total = math.floor(max_k / sstep + 0.01)
	local mi = 0
	for i = 0, total do
		local rv = i * sstep
		local is_maj = (i % 2 == 0)
		local a = math.rad(GEO.rpm_s + rv * GEO.deg_per_k)
		local ca, sa = math.cos(a), math.sin(a)
		local ri = is_maj and (GEO.r_arc - GEO.S * 0.036) or (GEO.r_arc - GEO.S * 0.020)
		local ro = is_maj and (GEO.r_arc + GEO.S * 0.030) or (GEO.r_arc + GEO.S * 0.012)
		local hd = false
		if is_maj then hd = (mi % 2 == 0); mi = mi + 1 end
		table.insert(GEO.ticks, {
			x1 = GEO.cx + ca * ri, y1 = GEO.cy + sa * ri,
			x2 = GEO.cx + ca * ro, y2 = GEO.cy + sa * ro,
			dx = GEO.cx + ca * GEO.r_dot, dy = GEO.cy + sa * GEO.r_dot,
			cx = GEO.cx + ca * GEO.r_lbl, cy = GEO.cy + sa * GEO.r_lbl,
			has_dot = hd, is_major = is_maj, is_red = (rv >= red_k - 0.01), label = tostring(math.floor(rv + 0.01)),
		})
	end
	local g = math.max(3, math.min(8, math.floor(prof.gears + 0.5)))
	local top = math.max(85.0, math.min(420.0, prof.vmax_kmh))
	ST.vgears = {}
	for i = 1, g do table.insert(ST.vgears, top * ((i / g) ^ 1.28)) end
end

function FN.read_rpm(veh, spd_kmh, accel_kmh_s, dt, prof)
	local run = true
	if PROBE.eng.status ~= false then
		local ok, v = pcall(vise.native.call, PROBE.eng.name, PROBE.eng.sig, veh)
		if ok and type(v) == "boolean" then PROBE.eng.status = true; run = v else PROBE.eng.status = false end
	end
	if not run then return 0.0, "off" end
	for _, p in ipairs(PROBE.rpm) do
		if p.status ~= false then
			local ok, raw = pcall(vise.native.call, p.name, p.sig, veh)
			if ok and type(raw) == "number" and raw >= 0.0 then
				p.status = true
				-- GET_VEHICLE_ENVEFF_SCALE у GTA VI 1.0.2.1 повертає реальні оберти (RPM), напр. 850..8500
				if raw > 15.0 then
					return math.max(0.0, math.min(prof.max_k, raw / 1000.0)), "native"
				elseif raw <= 0.05 then
					return 0.0, "native"
				else
					return prof.idle_k + math.max(0, math.min(1, (raw - 0.20) / 0.80)) * (prof.max_k - prof.idle_k), "native"
				end
			elseif not ok then
				p.status = false
			end
		end
	end
	ST.sim_t = ST.sim_t + dt
	if spd_kmh < 2.0 then return prof.idle_k + math.sin(ST.sim_t * 7.5) * 0.035, "sim" end
	local g = #ST.vgears
	for i, vm in ipairs(ST.vgears) do if spd_kmh <= vm then g = i; break end end
	local s0 = g == 1 and 0.0 or ST.vgears[g - 1] * 0.62
	local s1 = ST.vgears[g]
	local f = math.max(0, math.min(1, (spd_kmh - s0) / math.max(1, s1 - s0)))
	local lo = prof.idle_k + (prof.red_k - prof.idle_k) * 0.22
	local hi = prof.red_k + (prof.max_k - prof.red_k) * 0.68
	return math.max(prof.idle_k, math.min(prof.max_k - 0.05, lo + f * (hi - lo) + math.max(-0.45, math.min(0.75, accel_kmh_s * 0.018)))), "sim"
end

function FN.is_allowed(veh)
	local m = FN.val("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
	local vc = FN.val("VEHICLE::GET_VEHICLE_CLASS", "h->i32", veh)
	if type(vc) ~= "number" then vc = -1 end
	if m ~= nil then
		if FN.val("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", m) == true then return false, m, vc, "boat" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", m) == true then return false, m, vc, "heli" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", m) == true then return false, m, vc, "plane" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_TRAIN", "u64->b", m) == true then return false, m, vc, "train" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", m) == true then return false, m, vc, "bicycle" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_CAR", "u64->b", m) == true then return true, m, vc, "car" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", m) == true then return true, m, vc, "bike" end
		if FN.val("VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "u64->b", m) == true then return true, m, vc, "quad" end
	end
	if vc >= 0 then
		local ok = CFG.allowed_classes[vc] == true
		return ok, m, vc, ok and "class_ok" or "class_excluded"
	end
	return true, m, vc, "fallback"
end

function FN.near_workshop(veh)
	if not CFG.hide_in_workshops or veh == nil then
		ST.workshop_veh = nil
		return false
	end
	local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
	if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return false
	end
	local radius = (ST.workshop_veh == veh) and 28.0 or 20.0
	local r2 = radius * radius
	for _, m in ipairs(CFG.workshop_markers) do
		local dx, dy = x - m[1], y - m[2]
		if math.abs(z - m[3]) <= 7.0 and (dx * dx + dy * dy) <= r2 then
			ST.workshop_veh = veh
			return true
		end
	end
	ST.workshop_veh = nil
	return false
end

function FN.is_hidden(now)
	local fl = FN.val("MISC::_GET_PAUSE_STATE_FLAGS", "->u32")
	if type(fl) == "number" and fl % 8 ~= 0 then ST.dbg_hide = string.format("pause(0x%X)", fl); return true end
	if FN.val("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == true then ST.dbg_hide = "switch"; return true end
	if FN.val("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == true then ST.dbg_hide = "cutscene"; return true end
	if FN.val("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b") == false then ST.dbg_hide = "no_gameplay_cam"; return true end
	if CFG.hide_in_cinematic then
		if FN.val("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b") == true then ST.dbg_hide = "cinematic_cam"; return true end
		if FN.val("CAMERA::IS_CINEMATIC_IDLE_CAM_RENDERING", "->b") == true then ST.dbg_hide = "idle_cam"; return true end
	end
	if FN.val("CAMERA::IS_SCREEN_FADED_IN", "->b") == false then ST.dbg_hide = "not_faded_in"; return true end
	if FN.val("CAMERA::IS_SCREEN_FADED_OUT", "->b") == true then ST.dbg_hide = "faded_out"; return true end
	if FN.val("CAMERA::IS_SCREEN_FADING_OUT", "->b") == true then ST.dbg_hide = "fading_out"; return true end
	if ST.shop_open and ST.shop_at ~= nil and (now - ST.shop_at <= 600) then
		ST.dbg_hide = "shop_event"; return true
	end
	if CFG.hide_in_radio_wheel and ST.radio_open and ST.radio_at ~= nil and (now - ST.radio_at <= 500) then
		ST.dbg_hide = "radio_wheel"; return true
	end
	if CFG.hide_in_phone and ST.phone_at ~= nil and (now - ST.phone_at <= 450) then
		ST.dbg_hide = "phone"; return true
	end
	ST.dbg_hide = string.format("ok(fl=%s)", tostring(fl))
	return false
end

function FN.rect(x, y, w, h, c, r) vise.ui.draw_rect(GEO.ox + x, GEO.oy + y, w, h, c[1], c[2], c[3], c[4], r or 0) end
function FN.dot(cx, cy, r, c) FN.rect(cx - r, cy - r, r * 2, r * 2, c, r) end
function FN.line(x1, y1, x2, y2, th, c) vise.ui.draw_line(GEO.ox + x1, GEO.oy + y1, GEO.ox + x2, GEO.oy + y2, c[1], c[2], c[3], c[4], th or 1) end

function FN.measure(txt, f)
	local w, h = vise.ui.measure_text(txt, f)
	if w == 0 and f ~= nil then f = nil; w, h = vise.ui.measure_text(txt) end
	return w, h, f
end

function FN.text(x, y, txt, c, f, out)
	local o = math.max(1.0, out or 1.2)
	local sx, sy = GEO.ox + x, GEO.oy + y
	local s = COL.shadow
	vise.ui.draw_text(sx - o, sy, txt, s[1], s[2], s[3], s[4], f)
	vise.ui.draw_text(sx + o, sy, txt, s[1], s[2], s[3], s[4], f)
	vise.ui.draw_text(sx, sy - o, txt, s[1], s[2], s[3], s[4], f)
	vise.ui.draw_text(sx, sy + o, txt, s[1], s[2], s[3], s[4], f)
	vise.ui.draw_text(sx + o, sy + o, txt, s[1], s[2], s[3], s[4], f)
	vise.ui.draw_text(sx, sy, txt, c[1], c[2], c[3], c[4], f)
end

function FN.ctext(cx, cy, txt, c, f, out)
	local w, h, uf = FN.measure(txt, f)
	FN.text(cx - w * 0.5, cy - h * 0.5, txt, c, uf, out)
end

function FN.draw_logo()
	if not CFG.show_vehicle_logo or not ST.can_img then return end
	local x = GEO.ox + GEO.cx - GEO.logo_sz * 0.5
	local y = GEO.oy + GEO.cy - GEO.logo_sz * 0.5
	if ST.logo_path ~= nil then
		pcall(vise.ui.draw_image, ST.logo_path, x, y, GEO.logo_sz, GEO.logo_sz, 1, 1, 1, CFG.logo_alpha)
		return
	end
	if ST.logo_done then return end
	while ST.logo_idx <= #ST.logo_cands do
		local c = ST.logo_cands[ST.logo_idx]; ST.logo_idx = ST.logo_idx + 1
		local ok, res = pcall(vise.ui.draw_image, c, x, y, GEO.logo_sz, GEO.logo_sz, 1, 1, 1, CFG.logo_alpha)
		if not ok then ST.can_img = false; ST.logo_done = true; return end
		if res == true or res == nil then ST.logo_path = c; return end
	end
	ST.logo_done = true
end

function FN.draw_vec_spd(cx, ty, bw, bh, spd, c)
	local str = tostring(math.max(0, math.min(999, spd)))
	local len = #str
	local dw = len == 1 and bw * 0.38 or (len == 2 and bw * 0.34 or bw * 0.28)
	local gap = len == 3 and bw * 0.055 or bw * 0.065
	local t = math.max(4.0, dw * 0.22)
	local sx = cx - (len * dw + (len - 1) * gap) * 0.5
	local function pass(dx, dy, tt, col)
		for i = 1, len do
			local d = tonumber(string.sub(str, i, i))
			local seg = d and SEG_MAP[d]
			if seg then
				local x, y, hh, r, pad = sx + (i - 1) * (dw + gap) + dx, ty + dy, bh * 0.5, tt * 0.35, tt * 0.28
				if seg[1] then FN.rect(x + pad, y, dw - pad * 2, tt, col, r) end
				if seg[2] then FN.rect(x + dw - tt, y + pad, tt, hh - pad * 1.1, col, r) end
				if seg[3] then FN.rect(x + dw - tt, y + hh + pad * 0.1, tt, hh - pad * 1.1, col, r) end
				if seg[4] then FN.rect(x + pad, y + bh - tt, dw - pad * 2, tt, col, r) end
				if seg[5] then FN.rect(x, y + hh + pad * 0.1, tt, hh - pad * 1.1, col, r) end
				if seg[6] then FN.rect(x, y + pad, tt, hh - pad * 1.1, col, r) end
				if seg[7] then FN.rect(x + pad, y + hh - tt * 0.5, dw - pad * 2, tt, col, r) end
			end
		end
	end
	pass(2.0, 2.5, t + 1.5, COL.shadow)
	pass(0.0, 0.0, t, c)
end

function FN.draw_needle(cx, cy, nca, nsa, tail, tip, bw, tw, c, ox, oy)
	local len = tip + tail
	for i = 0, 5 do
		local t0, t1 = i / 6, (i + 1) / 6
		local r0, r1 = -tail + len * t0, -tail + len * t1
		FN.line(cx + nca * r0 + ox, cy + nsa * r0 + oy, cx + nca * r1 + ox, cy + nsa * r1 + oy, bw + (tw - bw) * ((t0 + t1) * 0.5), c)
	end
end

function FN.icon_fuel(cx, cy, s, c)
	local bw, bh = s * 0.62, s * 0.90
	local x, y = cx - bw * 0.5, cy - bh * 0.5
	FN.rect(x + 1.2, y + 1.6, bw, bh, COL.shadow, s * 0.12)
	FN.rect(x - s * 0.12 + 1.2, y + bh - s * 0.10 + 1.6, bw + s * 0.24, s * 0.14, COL.shadow, 2)
	FN.rect(x, y, bw, bh, c, s * 0.12)
	FN.rect(x + bw * 0.16, y + bh * 0.14, bw * 0.68, bh * 0.30, COL.cut_on, 1.5)
	FN.rect(x - s * 0.12, y + bh - s * 0.10, bw + s * 0.24, s * 0.14, c, 2)
	local hx = x + bw + s * 0.16
	FN.line(x + bw + 0.5, y + bh * 0.42, hx, y + bh * 0.42, 2, c)
	FN.line(hx, y + bh * 0.42, hx, y + bh * 0.72, 2, c)
	FN.line(hx, y + bh * 0.22, hx - s * 0.08, y + bh * 0.12, 2.2, c)
	FN.line(hx, y + bh * 0.22, hx, y + bh * 0.44, 2, c)
end

function FN.icon_arrow(cx, cy, s, dir, c, sh)
	local function pass(col, ox, oy)
		local sw = s * 0.42
		FN.rect(dir == -1 and (cx + ox) or (cx - sw + ox), cy - s * 0.17 + oy, sw, s * 0.34, col, 1)
		local hw = s * 0.48
		for i = 0, 5 do
			local hh = math.max(1.5, s * 0.90 * (1 - i / 6))
			local sx = dir == -1 and (cx - (i + 1) * (hw / 6) + ox) or (cx + i * (hw / 6) + ox)
			FN.rect(sx, cy - hh * 0.5 + oy, (hw / 6) + 0.7, hh, col, 0.5)
		end
	end
	pass(sh, 1.0, 1.4); pass(c, 0, 0)
end

function FN.icon_lights(cx, cy, s, high, c, sh, cut)
	local function pass(col, ox, oy, th, wc)
		local lx, ly = cx + s * 0.04 + ox, cy + oy
		FN.rect(lx - s * 0.06, ly - s * 0.36, s * 0.42, s * 0.72, col, s * 0.34)
		if wc then FN.rect(lx + s * 0.04, ly - s * 0.24, s * 0.24, s * 0.48, cut, s * 0.22) end
		local drop = high and 0 or s * 0.16
		for _, oy2 in ipairs({ -s * 0.25, 0, s * 0.25 }) do
			FN.line(lx - s * 0.16, ly + oy2, lx - s * 0.54, ly + oy2 + drop, th, col)
		end
	end
	pass(sh, 1.0, 1.4, 2.6, false); pass(c, 0, 0, 2.0, true)
end

function FN.icon_tcs(cx, cy, s, act, c, sh)
	local function pass(col, ox, oy, th)
		local tx, ty = cx + ox, cy - s * 0.42 + oy
		local blx, bly = cx - s * 0.44 + ox, cy + s * 0.24 + oy
		local brx, bry = cx + s * 0.44 + ox, cy + s * 0.24 + oy
		FN.line(tx, ty, brx, bry, th, col)
		FN.line(brx, bry, blx, bly, th, col)
		FN.line(blx, bly, tx, ty, th, col)
		FN.line(cx + ox, cy - s * 0.18 + oy, cx + ox, cy + s * 0.03 + oy, th + 0.4, col)
		FN.dot(cx + ox, cy + s * 0.14 + oy, s * 0.068, col)
		local sy = cy + s * 0.36 + oy
		FN.line(cx - s * 0.26 + ox, sy, cx - s * 0.16 + ox, sy + s * 0.10, th * 0.85, col)
		FN.line(cx + s * 0.26 + ox, sy, cx + s * 0.16 + ox, sy + s * 0.10, th * 0.85, col)
		if act then
			FN.line(cx - s * 0.14 + ox, sy + s * 0.10, cx - s * 0.05 + ox, sy + s * 0.20, th * 0.85, col)
			FN.line(cx + s * 0.14 + ox, sy + s * 0.10, cx + s * 0.05 + ox, sy + s * 0.20, th * 0.85, col)
		end
	end
	pass(sh, 1.0, 1.4, 2.5); pass(c, 0, 0, 1.8)
end

function FN.icon_abs(cx, cy, s, c, sh)
	local function pass(col, ox, oy, th)
		local x0, y0 = cx + ox, cy + oy
		-- Компактні дужки (ABS) як на справжній приборці
		local bw = s * 0.66
		local bh = s * 0.34
		FN.line(x0 - bw, y0 - bh * 0.55, x0 - bw * 0.80, y0 - bh, th, col)
		FN.line(x0 - bw, y0 - bh * 0.55, x0 - bw, y0 + bh * 0.55, th, col)
		FN.line(x0 - bw, y0 + bh * 0.55, x0 - bw * 0.80, y0 + bh, th, col)

		FN.line(x0 + bw, y0 - bh * 0.55, x0 + bw * 0.80, y0 - bh, th, col)
		FN.line(x0 + bw, y0 - bh * 0.55, x0 + bw, y0 + bh * 0.55, th, col)
		FN.line(x0 + bw, y0 + bh * 0.55, x0 + bw * 0.80, y0 + bh, th, col)

		-- Векторні літери A B S (чіткі при будь-якому розмірі)
		local h = s * 0.32
		local lw = s * 0.16
		local top, bot, mid = y0 - h, y0 + h, y0
		-- A
		local ax = x0 - s * 0.35
		FN.line(ax - lw, bot, ax, top, th, col)
		FN.line(ax, top, ax + lw, bot, th, col)
		FN.line(ax - lw * 0.6, mid + h * 0.25, ax + lw * 0.6, mid + h * 0.25, th, col)
		-- B
		local bx = x0
		FN.line(bx - lw * 0.8, top, bx - lw * 0.8, bot, th, col)
		FN.line(bx - lw * 0.8, top, bx + lw * 0.6, top, th, col)
		FN.line(bx - lw * 0.8, mid, bx + lw * 0.6, mid, th, col)
		FN.line(bx - lw * 0.8, bot, bx + lw * 0.6, bot, th, col)
		FN.line(bx + lw * 0.7, top, bx + lw * 0.7, mid, th, col)
		FN.line(bx + lw * 0.7, mid, bx + lw * 0.7, bot, th, col)
		-- S
		local sx = x0 + s * 0.35
		FN.line(sx - lw * 0.8, top, sx + lw * 0.8, top, th, col)
		FN.line(sx - lw * 0.8, top, sx - lw * 0.8, mid, th, col)
		FN.line(sx - lw * 0.8, mid, sx + lw * 0.8, mid, th, col)
		FN.line(sx + lw * 0.8, mid, sx + lw * 0.8, bot, th, col)
		FN.line(sx - lw * 0.8, bot, sx + lw * 0.8, bot, th, col)
	end
	pass(sh, 1.0, 1.3, 2.2); pass(c, 0, 0, 1.4)
end

function FN.icon_wiper(cx, cy, s, on, ph, c, sh)
	local function pass(col, ox, oy, th)
		local x0, y0 = cx + ox, cy + oy
		local tw, bw, ty, by = s * 0.52, s * 0.30, y0 - s * 0.32, y0 + s * 0.24
		FN.line(x0 - bw, by, x0 - tw, ty, th, col)
		FN.line(x0 + bw, by, x0 + tw, ty, th, col)
		FN.line(x0 - tw, ty, x0, ty - s * 0.12, th, col)
		FN.line(x0, ty - s * 0.12, x0 + tw, ty, th, col)
		FN.line(x0 - bw, by, x0, by - s * 0.06, th, col)
		FN.line(x0, by - s * 0.06, x0 + tw * 0.58, by, th, col)
		local ar = math.rad(on and (-90 + math.sin(ph * 5.2) * 44) or -122)
		FN.line(x0, by + s * 0.06, x0 + math.cos(ar) * s * 0.62, by + s * 0.06 + math.sin(ar) * s * 0.62, th + 0.3, col)
		FN.dot(x0, by + s * 0.06, s * 0.10, col)
	end
	pass(sh, 1.0, 1.4, 2.2); pass(c, 0, 0, 1.6)
end

FN.rebuild_geo(ST.prof)

if vise.events and type(vise.events.on) == "function" then
	pcall(vise.events.on, "speedo:lights", function(l, h) ST.evt_ll, ST.evt_lh, ST.evt_la = (l == true), (h == true), vise.perf.now_ms() end)
	pcall(vise.events.on, "speedo:indicators", function(l, r) ST.evt_il, ST.evt_ir, ST.evt_ia = (l == true), (r == true), vise.perf.now_ms() end)
	pcall(vise.events.on, "speedo:wipers", function(o) ST.evt_wo, ST.evt_wa = (o == true), vise.perf.now_ms() end)
	pcall(vise.events.on, "vo-tacho:shop-open", function(open)
		local t = vise.perf.now_ms()
		ST.shop_open = (open == true)
		ST.shop_at = (type(open) == "boolean") and t or nil
		if open == true then ST.shop_hide_until = t + CFG.workshop_resume_ms end
	end)
	pcall(vise.events.on, "vo-tacho:radio-open", function(open)
		ST.radio_open = (open == true)
		ST.radio_at = (type(open) == "boolean") and vise.perf.now_ms() or nil
	end)
	pcall(vise.events.on, "vo-tacho:phone-visible", function(vis)
		if vis == true then ST.phone_at = vise.perf.now_ms() end
	end)
end

vise.on_tick(function(dt)
	local now = (vise.perf and type(vise.perf.now_ms) == "function") and vise.perf.now_ms() or (ST.pulse_t * 1000.0)
	local pTogRaw    = FN.key_pressed(CFG.toggle_key, "L")
	local pDbgEq     = FN.key_pressed(CFG.debug_key, "EQUALS")
	local pDbgNum    = FN.key_pressed(CFG.debug_key_numpad, "ADD")
	local shift_d    = FN.key_down(CFG.debug_mod_vk) or FN.key_down(0xA0) or FN.key_down(0xA1)
	local unit_mod_d = (CFG.unit_mod_vk == CFG.debug_mod_vk) and shift_d or FN.key_down(CFG.unit_mod_vk)
	local pUnitRaw   = (CFG.unit_key == CFG.toggle_key) and pTogRaw or FN.key_pressed(CFG.unit_key, "L")
	local pUnit      = pUnitRaw and unit_mod_d
	local pTog       = pTogRaw and not (CFG.unit_key == CFG.toggle_key and unit_mod_d)
	local pDbg       = (pDbgEq or pDbgNum) and shift_d
	local pSnap      = FN.key_pressed(CFG.snapshot_key, "F11")
	local pTcs       = FN.key_pressed(CFG.tcs_key, "J")
	local pAbs       = FN.key_pressed(CFG.abs_key, "K")
	local pL, pR, srcL, srcR = false, false, nil, nil
	if CFG.show_turn_signals and CFG.sync_native_blinkers then
		pL, srcL = FN.blinker_list_pressed(CFG.kb_ind_left_keys, "bl_last_l", now)
		pR, srcR = FN.blinker_list_pressed(CFG.kb_ind_right_keys, "bl_last_r", now)
	end
	if pUnit then
		ST.use_mph = not ST.use_mph
		if vise.storage and type(vise.storage.set) == "function" then
			pcall(vise.storage.set, "speed_unit", ST.use_mph and "mph" or "kmh")
		end
	end
	if pTog then ST.enabled = not ST.enabled end
	if pDbg then ST.debug = not ST.debug; ST.scan_t = 1.0 end

	local sdt = (type(dt) == "number" and dt > 0.001 and dt < 0.25) and dt or 0.016
	ST.pulse_t = ST.pulse_t + sdt

	-- Повідомляємо інші моди (напр. wheelie_all.luau), що спідометр активний та передаємо його геометрію
	ST.hb_t = (ST.hb_t or 0) + sdt
	if ST.hb_t >= 0.45 and vise.events and type(vise.events.emit) == "function" then
		ST.hb_t = 0
		pcall(vise.events.emit, "orange_speedometer:heartbeat", {
			enabled = ST.enabled,
			hidden = ST.hidden,
			size = CFG.size,
			margin_right = CFG.margin_right,
			margin_bottom = CFG.margin_bottom,
			cx = GEO.cx,
			cy = GEO.cy,
			r_arc = GEO.r_arc,
			r_dot = GEO.r_dot,
			alpha_main = CFG.alpha_main,
			font_path = FONT.path,
		})
	end

	if not ST.enabled or not vise.native.available() then
		ST.show = false
		if ST.last_hb_enabled ~= ST.enabled and vise.events and type(vise.events.emit) == "function" then
			ST.last_hb_enabled = ST.enabled
			ST.hb_t = 0
			pcall(vise.events.emit, "orange_speedometer:heartbeat", {
				enabled = ST.enabled, hidden = ST.hidden,
				size = CFG.size, margin_right = CFG.margin_right, margin_bottom = CFG.margin_bottom,
				cx = GEO.cx, cy = GEO.cy, r_arc = GEO.r_arc, r_dot = GEO.r_dot,
				alpha_main = CFG.alpha_main, font_path = FONT.path,
			})
		end
		return
	end
	if CFG.hide_in_pause then
		if FN.is_hidden(now) then
			ST.hidden = true; ST.cam_hide_until = now + CFG.camera_resume_ms; ST.show = false
			if ST.last_hb_hidden ~= true and vise.events and type(vise.events.emit) == "function" then
				ST.last_hb_hidden = true
				ST.hb_t = 0
				pcall(vise.events.emit, "orange_speedometer:heartbeat", {
					enabled = ST.enabled, hidden = true,
					size = CFG.size, margin_right = CFG.margin_right, margin_bottom = CFG.margin_bottom,
					cx = GEO.cx, cy = GEO.cy, r_arc = GEO.r_arc, r_dot = GEO.r_dot,
					alpha_main = CFG.alpha_main, font_path = FONT.path,
				})
			end
			return
		end
		if now < ST.cam_hide_until or now < ST.shop_hide_until then ST.hidden = true; ST.show = false; return end
	end
	if ST.last_hb_hidden ~= false or ST.last_hb_enabled ~= ST.enabled then
		ST.last_hb_hidden = false
		ST.last_hb_enabled = ST.enabled
		ST.hb_t = 1.0
	end
	ST.hidden = false

	local ped = FN.val("PLAYER::PLAYER_PED_ID", "->h")
	if not vise.native.handle_valid(ped) then
		ST.show = false; FN.reset_tcs(ST.veh); FN.reset_abs(ST.veh); ST.veh = nil; FN.reset_ind(); ST.reason = "no_ped"; return
	end

	local veh = FN.val("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not vise.native.handle_valid(veh)
		or FN.val("ENTITY::DOES_ENTITY_EXIST", "h->b", veh) ~= true
		or FN.val("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", ped, veh) ~= true then
		ST.show = false; FN.reset_tcs(ST.veh); FN.reset_abs(ST.veh); ST.veh = nil; ST.base = nil
		ST.mdl_slug, ST.mdl_hash, ST.logo_path, ST.logo_done = "", "", nil, true
		FN.reset_ind()
		ST.spd, ST.prev_spd, ST.rpm_tgt, ST.rpm, ST.rpm_src = 0, 0, 0, 0, "none"
		ST.fuel_ok, ST.fuel_cap, ST.fuel_lvl = false, nil, nil
		ST.lts_low, ST.lts_high, ST.ind_l, ST.ind_r, ST.ind_mask, ST.wpr_on = false, false, false, false, 0, false
		ST.cls, ST.reason = -1, "on_foot"
		return
	end

	if CFG.driver_only and FN.val("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32,b->h", veh, -1, false) ~= ped then
		ST.show = false; ST.reason = "passenger"; return
	end

	local ok, mdl, vc, rsn = FN.is_allowed(veh)
	ST.cls, ST.reason, ST.show = vc, rsn, ok
	if not ok then FN.reset_tcs(ST.veh); FN.reset_abs(ST.veh); ST.veh = nil; return end
	ST.last_ms = now

	local changed = (veh ~= ST.veh)
	if changed then
		FN.reset_tcs(ST.veh)
		FN.reset_abs(ST.veh)
		ST.veh = veh; ST.base = nil; ST.dbg_diff = "(F11 w/ blinkers OFF)"
		FN.reset_ind()
		ST.prof = FN.build_profile(veh, mdl, vc, rsn)
		FN.rebuild_geo(ST.prof)
		ST.rpm = math.min(ST.rpm, ST.prof.max_k)
		ST.mdl_slug = FN.read_model_slug(mdl)
		ST.mdl_hash = FN.fmt_hash(mdl)
		FN.build_logos(ST.mdl_slug, ST.mdl_hash, rsn)
		ST.slow_t, ST.scan_t = 1.0, 1.0
	end

	if pTcs then
		ST.tcs_on = not ST.tcs_on
		FN.reset_tcs(veh)
	end
	if pAbs then
		ST.abs_on = not ST.abs_on
		FN.reset_abs(veh)
	end

	local mps = FN.val("ENTITY::GET_ENTITY_SPEED", "h->f32", veh)
	if FN.nonneg(mps) then ST.prev_spd = ST.spd; ST.spd = mps * 3.6 end
	if CFG.hide_in_pause and CFG.hide_in_workshops and ST.spd <= CFG.workshop_hide_max_kmh and FN.near_workshop(veh) then
		ST.shop_hide_until = now + CFG.workshop_resume_ms
		ST.hidden = true
		ST.show = false
		ST.dbg_hide = "workshop_zone"
		if ST.last_hb_hidden ~= true and vise.events and type(vise.events.emit) == "function" then
			ST.last_hb_hidden = true
			ST.hb_t = 0
			pcall(vise.events.emit, "orange_speedometer:heartbeat", {
				enabled = ST.enabled, hidden = true,
				size = CFG.size, margin_right = CFG.margin_right, margin_bottom = CFG.margin_bottom,
				cx = GEO.cx, cy = GEO.cy, r_arc = GEO.r_arc, r_dot = GEO.r_dot,
				alpha_main = CFG.alpha_main, font_path = FONT.path,
			})
		end
		return
	end
	local acc_k = (ST.spd - ST.prev_spd) / sdt

	if CFG.show_turn_signals then
		FN.update_blinkers(now, pL, pR, srcL, srcR)
	end

	ST.rpm_tgt, ST.rpm_src = FN.read_rpm(veh, ST.spd, acc_k, sdt, ST.prof)
	if ST.tcs_on and ST.rpm_src == "sim" and ST.spd < CFG.tcs_launch_max_kmh then
		ST.rpm_tgt = math.min(ST.rpm_tgt, ST.prof.red_k * 0.78)
	end
	FN.update_tcs(veh, ST.spd, acc_k / 3.6, sdt, now)
	FN.update_abs(veh, ST.spd, acc_k / 3.6, sdt, now)
	local rrate = ST.tcs_act and (CFG.needle_smooth * 0.55) or CFG.needle_smooth
	ST.rpm = ST.rpm + (ST.rpm_tgt - ST.rpm) * math.min(1.0, sdt * rrate)

	ST.slow_t = ST.slow_t + sdt
	ST.scan_t = ST.scan_t + sdt
	if ST.slow_t >= 0.1 or pSnap then
		ST.slow_t = 0
		local cap, lvl = FN.read_tank(veh)
		if cap ~= nil and lvl ~= nil then
			ST.fuel_cap, ST.fuel_lvl, ST.fuel_ok = cap, lvl, true
			ST.fuel_tgt = math.max(0, math.min(1, lvl / cap))
			if changed then ST.fuel = ST.fuel_tgt end
		else
			ST.fuel_cap, ST.fuel_lvl, ST.fuel_ok, ST.fuel_tgt, ST.fuel = nil, nil, false, 0, 0
		end
		if ST.debug then ST.dbg_tr = FN.read_traction(veh) end
		if CFG.show_status_icons then
			if CFG.wipers_from_rain or ST.debug then
				if ST.rain_ok ~= false then
					local rok, rv = pcall(vise.native.call, "MISC::GET_RAIN_LEVEL", "->f32")
					if rok and type(rv) == "number" then ST.rain_ok = true; ST.dbg_rain = rv else ST.rain_ok = false end
				end
			end
			local ds = ST.debug and (ST.scan_t >= 0.20)
			if ds then ST.scan_t = 0 end
			ST.lts_low, ST.lts_high, ST.lts_src = FN.read_lights(veh, now, ds, pSnap)
			ST.wpr_on, ST.wpr_src = FN.read_wpr(veh, now)
		end
	end
	if CFG.show_status_icons and CFG.show_turn_signals then
		ST.ind_l, ST.ind_r, ST.ind_mask, ST.ind_src = FN.read_ind(veh, now)
	end
	if ST.fuel_ok then ST.fuel = ST.fuel + (ST.fuel_tgt - ST.fuel) * math.min(1.0, sdt * CFG.fuel_smooth) end
end)

vise.on_unload(function()
	if vise.events and type(vise.events.emit) == "function" then
		pcall(vise.events.emit, "orange_speedometer:unloaded", true)
	end
	if vise.native.available() then
		local v = ST.tcs_mod_veh or ST.tcs_fric_veh or ST.tcs_hnd_veh or ST.abs_hnd_veh or ST.abs_brake_veh
		FN.restore_tcs(v)
		FN.restore_abs(v)
	end
end)

vise.ui.on_hud(function()
	local now = vise.perf.now_ms()
	if not ST.enabled or ST.hidden or not ST.show or ST.last_ms == 0 or (now - ST.last_ms > CFG.sample_stale_ms) then return end
	local vw, vh = vise.ui.viewport_size()
	if not vw or not vh or vw < GEO.S or vh < GEO.S then return end
	GEO.ox = vw - CFG.margin_right - GEO.S
	GEO.oy = vh - CFG.margin_bottom - GEO.S

	-- 0. Логотип авто
	FN.draw_logo()

	-- 1. Аналогова шкала палива
	if CFG.show_fuel_gauge then
		local fc = math.max(0, math.min(1, ST.fuel))
		local low = ST.fuel_ok and fc <= CFG.reserve_fraction
		local warn = ST.fuel_ok and fc <= CFG.warn_fraction
		for i = 1, #GEO.f_pts - 1 do
			local a, b = GEO.f_pts[i], GEO.f_pts[i + 1]
			FN.line(a.x + 1.5, a.y + 2.0, b.x + 1.5, b.y + 2.0, GEO.arc_th + 1.5, COL.shadow)
		end
		for i = 1, #GEO.f_pts - 1 do
			local a, b = GEO.f_pts[i], GEO.f_pts[i + 1]
			FN.line(a.x, a.y, b.x, b.y, GEO.arc_th, not ST.fuel_ok and COL.dim or (b.is_red and COL.red or COL.white))
		end
		for _, ft in ipairs(GEO.f_ticks) do
			local col = not ST.fuel_ok and COL.dim or (ft.is_red and COL.red or COL.white)
			local tw = ft.is_maj and GEO.maj_w or GEO.min_w
			FN.line(ft.x1 + 1.2, ft.y1 + 1.8, ft.x2 + 1.2, ft.y2 + 1.8, tw + 1.0, COL.shadow)
			FN.line(ft.x1, ft.y1, ft.x2, ft.y2, tw, col)
			if ft.has_dot then FN.dot(ft.dx + 1.2, ft.dy + 1.8, GEO.dot_r * 0.85 + 0.6, COL.shadow); FN.dot(ft.dx, ft.dy, GEO.dot_r * 0.85, col) end
		end
		FN.ctext(GEO.fe_x, GEO.fe_y, "E", ST.fuel_ok and COL.red or COL.dim, FONT.unit, 1.2)
		FN.ctext(GEO.ff_x, GEO.ff_y, "F", ST.fuel_ok and COL.white or COL.dim, FONT.unit, 1.2)
		local fcol = low and { COL.red[1], COL.red[2], COL.red[3], (0.55 + 0.45 * math.sin(ST.pulse_t * 7.5)) * CFG.alpha_main } or (warn and COL.amber or COL.white)
		if ST.fuel_ok then
			local fa = math.rad(GEO.fs + GEO.fsw * fc)
			FN.draw_needle(GEO.fcx, GEO.fcy, math.cos(fa), math.sin(fa), GEO.S * 0.032, GEO.fr - GEO.S * 0.042, GEO.S * 0.025, GEO.S * 0.008, COL.shadow, 1.4, 2.2)
			FN.draw_needle(GEO.fcx, GEO.fcy, math.cos(fa), math.sin(fa), GEO.S * 0.032, GEO.fr - GEO.S * 0.042, GEO.S * 0.022, GEO.S * 0.007, fcol, 0, 0)
		end
		local ccol = ST.fuel_ok and fcol or COL.dim
		FN.dot(GEO.fcx + 1.2, GEO.fcy + 2.0, GEO.S * 0.027, COL.shadow)
		FN.dot(GEO.fcx, GEO.fcy, GEO.S * 0.024, ccol)
		if CFG.show_fuel_icon then FN.icon_fuel(GEO.fi_x, GEO.fi_y, GEO.S * 0.068, ccol) end
		if CFG.show_fuel_liters and ST.fuel_ok and ST.fuel_lvl ~= nil then
			FN.ctext(GEO.fi_x, GEO.fi_y + GEO.S * 0.068, string.format("%.0fL", ST.fuel_lvl), fcol, FONT.unit, 1.1)
		end
	end

	-- 2. Дуга тахометра
	for i = 1, #GEO.arc_pts - 1 do
		local a, b = GEO.arc_pts[i], GEO.arc_pts[i + 1]
		FN.line(a.x + 1.5, a.y + 2.0, b.x + 1.5, b.y + 2.0, GEO.arc_th + 1.5, COL.shadow)
	end
	for i = 1, #GEO.arc_pts - 1 do
		local a, b = GEO.arc_pts[i], GEO.arc_pts[i + 1]
		FN.line(a.x, a.y, b.x, b.y, GEO.arc_th, b.is_red and COL.red or COL.white)
	end

	-- 3. Поділки і цифри тахометра
	for _, tk in ipairs(GEO.ticks) do
		local col = tk.is_red and COL.red or COL.white
		local tw = tk.is_major and GEO.maj_w or GEO.min_w
		FN.line(tk.x1 + 1.2, tk.y1 + 1.8, tk.x2 + 1.2, tk.y2 + 1.8, tw + 1.0, COL.shadow)
		FN.line(tk.x1, tk.y1, tk.x2, tk.y2, tw, col)
		if tk.has_dot then FN.dot(tk.dx + 1.2, tk.dy + 1.8, GEO.dot_r + 0.7, COL.shadow); FN.dot(tk.dx, tk.dy, GEO.dot_r, col) end
		if tk.is_major then FN.ctext(tk.cx, tk.cy, tk.label, col, FONT.label, 1.3) end
	end

	-- 4. Поворотники всередині тахометра (вимкнено через CFG.show_turn_signals = false)
	if CFG.show_status_icons and CFG.show_turn_signals then
		local bon = math.sin(ST.pulse_t * 9.5) > 0
		local onL, onR = ST.ind_l and bon, ST.ind_r and bon
		FN.icon_arrow(GEO.bl_lx, GEO.bl_y, GEO.bl_sz, -1, onL and COL.green or COL.icon_off, onL and COL.shadow or COL.shadow_off)
		FN.icon_arrow(GEO.bl_rx, GEO.bl_y, GEO.bl_sz,  1, onR and COL.green or COL.icon_off, onR and COL.shadow or COL.shadow_off)
	end

	-- 5. Стрілка тахометра
	local na = math.rad(GEO.rpm_s + math.max(0, math.min(ST.prof.max_k + 0.15, ST.rpm)) * GEO.deg_per_k)
	local in_red = ST.rpm >= ST.prof.red_k
	local ncol = (CFG.needle_redzone_tint and in_red) and COL.red or COL.white
	FN.draw_needle(GEO.cx, GEO.cy, math.cos(na), math.sin(na), GEO.S * 0.055, GEO.r_arc - GEO.S * 0.055, GEO.S * 0.036, GEO.S * 0.011, COL.shadow, 1.8, 3.0)
	FN.draw_needle(GEO.cx, GEO.cy, math.cos(na), math.sin(na), GEO.S * 0.055, GEO.r_arc - GEO.S * 0.055, GEO.S * 0.032, GEO.S * 0.009, ncol, 0, 0)
	FN.dot(GEO.cx + 1.5, GEO.cy + 2.5, GEO.S * 0.038, COL.shadow)
	FN.dot(GEO.cx, GEO.cy, GEO.S * 0.035, ncol)
	if CFG.show_rpm_label then FN.ctext(GEO.cx - GEO.S * 0.08, GEO.cy + GEO.S * 0.165, "RPM", COL.dim, FONT.unit, 1.2) end

	-- 6. Велика швидкість
	local bx, bw, by, bh = GEO.S * 0.49, GEO.S * 0.50, GEO.S * 0.59, GEO.S * 0.26
	local bcx = bx + bw * 0.5
	local disp_spd = ST.use_mph and (ST.spd * 0.62137119) or ST.spd
	local si = math.floor(disp_spd + 0.5)
	local scol = (CFG.speed_redzone_tint and in_red) and COL.red or COL.white
	if FONT.speed ~= nil then
		local sw, sh, uf = FN.measure(tostring(si), FONT.speed)
		if uf ~= nil then FN.text(bcx - sw * 0.5, by + (bh - sh) * 0.35, tostring(si), scol, uf, 2.5)
		else FN.draw_vec_spd(bcx, by, bw, bh, si, scol) end
	else
		FN.draw_vec_spd(bcx, by, bw, bh, si, scol)
	end
	FN.ctext(bcx, by + bh + GEO.S * 0.042, ST.use_mph and "MPH" or "KM/H", COL.white, FONT.unit, 1.3)

	-- 7. Нижня панель: Фари | ABS | ПБС (TCS) | Двірники
	if CFG.show_status_icons then
		local al = ST.lts_low or ST.lts_high
		FN.icon_lights(GEO.ix_lts, GEO.iy, GEO.isz * 1.02, ST.lts_high, ST.lts_high and COL.blue or (ST.lts_low and COL.green or COL.icon_off), al and COL.shadow or COL.shadow_off, al and COL.cut_on or COL.cut_off)
		local ac = not ST.abs_on and COL.icon_off or (ST.abs_act and ((math.sin(ST.pulse_t * 18) > -0.15) and COL.amber_hi or COL.amber) or COL.white)
		FN.icon_abs(GEO.ix_abs, GEO.iy_assist, GEO.isz * 1.02, ac, ST.abs_on and COL.shadow or COL.shadow_off)
		local tc = not ST.tcs_on and COL.icon_off or (ST.tcs_act and ((math.sin(ST.pulse_t * 16) > -0.15) and COL.amber_hi or COL.amber) or COL.amber)
		FN.icon_tcs(GEO.ix_tcs, GEO.iy_assist, GEO.isz * 1.02, ST.tcs_act, tc, ST.tcs_on and COL.shadow or COL.shadow_off)
		FN.icon_wiper(GEO.ix_wpr, GEO.iy, GEO.isz * 1.02, ST.wpr_on, ST.pulse_t, ST.wpr_on and COL.cyan or COL.icon_off, ST.wpr_on and COL.shadow or COL.shadow_off)
	end

	-- 8. Дебаг (Shift + +)
	if ST.debug then
		local fd = ST.fuel_ok and string.format("%.1f/%.1fL", ST.fuel_lvl, ST.fuel_cap) or "NO_TANK"
		FN.text(-220, -82, string.format("cls=%d vmax=%.0f rpm=%.2fk/%s fuel=%s unit=%s", ST.cls, ST.prof.vmax_kmh, ST.rpm, ST.rpm_src, fd, ST.use_mph and "MPH" or "KM/H"), COL.dim, FONT.unit, 1.0)
		FN.text(-220, -66, string.format("tcs=%s abs=%s tr=%s", ST.tcs_str, ST.abs_str, ST.dbg_tr), COL.dim, FONT.unit, 1.0)
		FN.text(-220, -50, string.format("hl=%d(%d,%d) ls=%d(%d,%d) -> L=%s H=%s (%s)", ST.dbg_hl_ret, ST.dbg_hl, ST.dbg_hl_b2, ST.dbg_ls_ret, ST.dbg_ls, ST.dbg_ls_b2, ST.lts_low and "T" or "F", ST.lts_high and "T" or "F", ST.lts_src), COL.dim, FONT.unit, 1.0)
		FN.text(-220, -34, string.format("pad=%s ind=%d(%s) wpr=%s(%s,rain=%.2f) lfu=%s lf=%s", ST.dbg_pad, ST.ind_mask, ST.ind_src, ST.wpr_on and "ON" or "OFF", ST.wpr_src, ST.dbg_rain, ST.dbg_lfu, ST.dbg_lf), COL.dim, FONT.unit, 1.0)
		FN.text(-220, -18, string.format("mdl=%s hash=%s logo=%s | hide=%s | CHG: %s", ST.mdl_slug ~= "" and ST.mdl_slug or "-", ST.mdl_hash, ST.logo_path or "none", ST.dbg_hide, ST.dbg_diff), COL.amber, FONT.unit, 1.0)
	end
end)

vise.log("[orange_speedometer] v0.5.1 Loaded OK | toggle=L | unit=Shift+L (" .. (ST.use_mph and "MPH" or "KM/H") .. ") | TCS(J)+ABS(K)=handling+ESP | wipers=rain | blinkers=edge_vk | debug=Shift+ | font=" .. tostring(FONT.path or "vector_fallback"))