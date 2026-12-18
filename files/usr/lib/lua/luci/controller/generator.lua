-- Config Generator: controller LuCI.
-- Menu: Services -> Config Generator. Data di /etc/openclash/generator/.

module("luci.controller.generator", package.seeall)

local http = require "luci.http"
local sys = require "luci.sys"
local fs = require "nixio.fs"
local disp = require "luci.dispatcher"
local tpl = require "luci.template"
local jsonc = require "luci.jsonc"
local core = require "luci.model.generator_core"

local CONFDIR = "/etc/openclash/config"

local function esc(v)
	v = tostring(v or "")
	v = v:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
	return v
end

-- Parse body POST mentah supaya field bernama sama (checkbox array) tidak hilang.
local POST = {}

local function url_decode(s)
	s = s:gsub("+", " ")
	s = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
	return s
end

local function parse_multimap(body)
	local out = {}
	for pair in body:gmatch("[^&]+") do
		local k, v = pair:match("^([^=]*)=?(.*)$")
		if k then
			k = url_decode(k)
			out[k] = out[k] or {}
			table.insert(out[k], url_decode(v))
		end
	end
	return out
end

local function fv(name)
	local t = POST[name]
	if t and #t > 0 then
		return t[#t]
	end
	local v = http.formvalue(name)
	if type(v) == "table" then
		return v[#v]
	end
	return v
end

local function fv_all(name)
	local t = POST[name]
	if t and #t > 0 then
		return t
	end
	local v = http.formvalue(name)
	if type(v) == "table" then
		return v
	end
	if v and v ~= "" then
		return { v }
	end
	return {}
end

local function values_of(name)
	return fv_all(name)
end

local function split_list(v)
	local out = {}
	for item in tostring(v or ""):gmatch("[^,;\n]+") do
		item = core.trim(item)
		if item ~= "" then out[#out + 1] = item end
	end
	return out
end

local function is_checked(name)
	return core.truthy(fv(name))
end

local function build_url(extra)
	local base = disp.build_url("admin", "services", "generator")
	if extra and extra ~= "" then
		return base .. "?" .. extra
	end
	return base
end

local function redirect(msg, err)
	local q = {}
	if msg then q[#q + 1] = "msg=" .. http.urlencode(msg) end
	if err then q[#q + 1] = "err=" .. http.urlencode(err) end
	http.redirect(build_url(table.concat(q, "&")))
end

-- ---------------------------------------------------------------------------
-- actions
-- ---------------------------------------------------------------------------

local function find_account(d, slug)
	for i, a in ipairs(d.accounts) do
		if a.slug == slug then return a, i end
	end
	return nil
end

local function find_bug(d, slug)
	for i, b in ipairs(d.bugs) do
		if b.slug == slug then return b, i end
	end
	return nil
end

local function do_preset(d)
	local name = fv("preset_name")
	if not name then return nil, "Preset tidak dipilih." end
	local ok, err = core.apply_preset(d, name)
	if not ok then return nil, err end
	core.save(d)
	core.write_accounts_conf(d)
	return "Preset " .. name .. " diterapkan.", nil
end

local function apply_active_config()
	local path = (sys.exec("uci -q get openclash.config.config_path") or ""):gsub("%s+$", "")
	if path ~= "" and fs.access(path) then
		sys.call("touch " .. path)
		sys.call("/etc/init.d/openclash restart >/dev/null 2>&1")
		return true
	end
	return false
end

local function account_changed(old, acc)
	if not old then return true end
	for _, k in ipairs({ "server", "ws_tls_name", "wildcard_suffix", "credential", "port", "enabled" }) do
		if tostring(old[k]) ~= tostring(acc[k]) then return true end
	end
	return false
end

local function do_account_save(d)
	local slug0 = fv("a_slug") or ""
	local name = core.trim(fv("a_name"))
	if name == "" then return nil, "Nama akun wajib diisi." end
	local slug = core.slugify(name)
	local acc
	local old_snapshot
	if slug0 ~= "" then
		acc = select(1, find_account(d, slug0))
		if acc then
			old_snapshot = {}
			for k, v in pairs(acc) do old_snapshot[k] = v end
		end
	end
	if acc then
		if slug ~= slug0 then
			acc.slug = slug
		end
	else
		if find_account(d, slug) then return nil, "Akun dengan nama itu sudah ada." end
		acc = { slug = slug, enabled = true }
		d.accounts[#d.accounts + 1] = acc
	end
	acc.name = name
	acc.server = core.trim(fv("a_server"))
	acc.ws_tls_name = core.trim(fv("a_ws_tls_name"))
	acc.wildcard_suffix = core.trim(fv("a_wildcard_suffix"))
	acc.credential = core.trim(fv("a_credential"))
	acc.port = core.trim(fv("a_port"))
	acc.note = core.trim(fv("a_note"))
	acc.expires = core.trim(fv("a_expires"))
	acc.enabled = is_checked("a_enabled")
	core.save(d)
	core.write_accounts_conf(d)
	local changed = account_changed(old_snapshot, acc)
	if changed and apply_active_config() then
		return "Akun " .. name .. " disimpan. OpenClash di-restart untuk menerapkan akun baru.", nil
	end
	return "Akun " .. name .. " disimpan.", nil
end

local function do_account_delete(d)
	local slug = fv("slug")
	if not slug then return nil, "Akun tidak ditemukan." end
	for i, a in ipairs(d.accounts) do
		if a.slug == slug then
			table.remove(d.accounts, i)
			core.save(d)
			core.write_accounts_conf(d)
			apply_active_config()
			return "Akun dihapus.", nil
		end
	end
	return nil, "Akun tidak ditemukan."
end

local function do_account_dup(d)
	local slug = fv("slug")
	local src = find_account(d, slug)
	if not src then return nil, "Akun tidak ditemukan." end
	local copy = {}
	for k, v in pairs(src) do copy[k] = v end
	copy.name = src.name .. " 2"
	copy.slug = core.slugify(copy.name)
	if find_account(d, copy.slug) then return nil, "Akun duplikat sudah ada." end
	d.accounts[#d.accounts + 1] = copy
	core.save(d)
	core.write_accounts_conf(d)
	apply_active_config()
	return "Akun diduplikasi.", nil
end

local function do_bug_save(d)
	local slug0 = fv("b_slug") or ""
	local name = core.trim(fv("b_name"))
	local address = core.trim(fv("b_address"))
	if name == "" then return nil, "Nama bug wajib diisi." end
	if address == "" then return nil, "Alamat bug wajib diisi." end
	local methods = values_of("methods")
	local protocols = values_of("protocols")
	if #methods == 0 then return nil, "Pilih minimal satu metode." end
	if #protocols == 0 then return nil, "Pilih minimal satu protokol." end

	local slug = core.slugify(name)
	local bug
	if slug0 ~= "" then bug = select(1, find_bug(d, slug0)) end
	if bug then
		if slug ~= slug0 and select(1, find_bug(d, slug)) then
			return nil, "Bug dengan nama itu sudah ada."
		end
		bug.slug = slug
	else
		if find_bug(d, slug) then return nil, "Bug dengan nama itu sudah ada." end
		bug = { slug = slug, ov = {} }
		d.bugs[#d.bugs + 1] = bug
	end
	bug.name = name
	bug.address = address
	bug.methods = methods
	bug.protocols = protocols
	bug.accounts = values_of("b_accounts")
	bug.ov = {
		server = core.trim(fv("ov_server")),
		sni = core.trim(fv("ov_sni")),
		host = core.trim(fv("ov_host")),
		path = core.trim(fv("ov_path")),
		port = core.trim(fv("ov_port")),
		cipher = core.trim(fv("ov_cipher")),
		alter_id = core.trim(fv("ov_alter_id")),
		udp = fv("ov_udp") or "",
		tls = fv("ov_tls") or "",
		skip_cert_verify = fv("ov_skip_cert_verify") or "",
	}
	core.save(d)
	return "Bug " .. name .. " disimpan.", nil
end

local function do_bug_delete(d)
	local slug = fv("slug")
	for i, b in ipairs(d.bugs) do
		if b.slug == slug then
			table.remove(d.bugs, i)
			core.save(d)
			return "Bug dihapus.", nil
		end
	end
	return nil, "Bug tidak ditemukan."
end

-- Fallback server-side kalau payload dari browser kosong (mis. JS mati).
local function fetch_remote_cards()
	for _, url in ipairs(core.BUGS_URLS or {}) do
		local out = sys.exec('wget -q -T 8 -O - "' .. url .. '" 2>/dev/null')
		if out and out:find('"cards"', 1, true) then return out end
		out = sys.exec('curl -fsSL --max-time 8 "' .. url .. '" 2>/dev/null')
		if out and out:find('"cards"', 1, true) then return out end
	end
	return nil
end

local function do_bug_live_update(d)
	local payload = fv("payload") or ""
	if payload == "" then
		payload = fetch_remote_cards() or ""
	end
	if payload == "" then
		return nil, "Gagal mengambil data bug dari GitHub. Coba lagi saat koneksi internet tersedia."
	end
	if fs.access(core.DATA) then
		local raw = fs.readfile(core.DATA)
		if raw then fs.writefile(core.DATA .. ".bak", raw) end
	end
	local summary, err = core.merge_cards(d, payload)
	if not summary then
		return nil, err or "Gagal merge data bug remote."
	end
	core.save(d)
	return string.format("Update bug selesai: %d baru, %d diperbarui, %d tetap, %d dilewati (remote v%d).",
		summary.added, summary.updated, summary.unchanged, summary.skipped, summary.version or 0), nil
end

local function do_defaults_save(d)
	local g = d.general
	for _, key in ipairs({
		"name_format", "port", "path_trojan", "path_vless", "path_vmess",
		"cipher_vless", "cipher_vmess", "alter_id_vmess",
	}) do
		local v = fv("d_" .. key)
		if v ~= nil then g[key] = core.trim(v) end
	end
	g.udp = is_checked("d_udp")
	g.tls = is_checked("d_tls")
	g.skip_cert_verify = is_checked("d_skip_cert_verify")
	core.save(d)
	return "Default proxy disimpan.", nil
end

local function do_groups_save(d)
	local fl = d.flags
	fl.group_bug = is_checked("fl_group_bug")
	fl.group_mode = is_checked("fl_group_mode")
	fl.load_balance = is_checked("fl_load_balance")
	fl.select = is_checked("fl_select")
	fl.url_test = is_checked("fl_url_test")
	fl.fallback = is_checked("fl_fallback")
	fl.manual_select = is_checked("fl_manual_select")
	fl.bug_group_type = fv("fl_bug_group_type") or "load-balance"

	local rows = tonumber(fv("g_rows")) or 0
	local groups = {}
	for i = 1, rows do
		local name = core.trim(fv("g_name_" .. i))
		local del = core.truthy(fv("g_del_" .. i))
		if not del and name ~= "" then
			groups[#groups + 1] = {
				name = name,
				type = fv("g_type_" .. i) or "select",
				strategy = fv("g_strategy_" .. i) or "",
				url = core.trim(fv("g_url_" .. i)),
				interval = core.trim(fv("g_interval_" .. i)),
				timeout = core.trim(fv("g_timeout_" .. i)),
				tolerance = core.trim(fv("g_tolerance_" .. i)),
				lazy = core.truthy(fv("g_lazy_" .. i)),
				members = split_list(fv("g_members_" .. i)),
			}
		end
	end
	d.groups = groups
	core.save(d)
	return "Konfigurasi grup disimpan.", nil
end

local function do_rules_save(d)
	local g = d.general
	g.dns_enable = is_checked("dns_enable")
	g.fake_ip = is_checked("dns_fake_ip")
	g.adblock = is_checked("rule_adblock")
	g.ad_domain = is_checked("rule_ad_domain")
	g.lan_direct = is_checked("rule_lan_direct")
	g.game_direct = is_checked("rule_game_direct")
	g.game_direct_mode = fv("game_direct_mode") or "geosite"

	local ns = core.trim(fv("dns_nameserver"))
	if ns ~= "" then g.nameserver = split_list(ns) end
	local fb = core.trim(fv("dns_fallback"))
	if fb ~= "" then g.fallback = split_list(fb) end
	local pn = core.trim(fv("dns_proxy_server_nameserver"))
	if pn ~= "" then g.proxy_server_nameserver = split_list(pn) end
	local ff = core.trim(fv("dns_fake_ip_filter"))
	if ff ~= "" then g.fake_ip_filter = split_list(ff) end
	local fir = core.trim(fv("dns_fake_ip_range"))
	if fir ~= "" then g.fake_ip_range = fir end

	local rows = tonumber(fv("r_rows")) or 0
	local rules = {}
	for i = 1, rows do
		local typ = core.trim(fv("r_type_" .. i))
		local del = core.truthy(fv("r_del_" .. i))
		if not del and typ ~= "" then
			rules[#rules + 1] = {
				type = typ,
				payload = core.trim(fv("r_payload_" .. i)),
				target = core.trim(fv("r_target_" .. i)),
				no_resolve = core.truthy(fv("r_nr_" .. i)),
			}
		end
	end
	-- sinkronisasi ceklis ADBLOCK / AD DOMAIN / LAN DIRECT dengan baris rules
	local function insert_before_match(r)
		local idx = #rules + 1
		for i, x in ipairs(rules) do
			if (x.type or ""):upper() == "MATCH" then idx = i break end
		end
		table.insert(rules, idx, r)
	end
	local function contains(pred)
		for _, r in ipairs(rules) do if pred(r) then return true end end
		return false
	end
	local function drop_if(pred)
		for i = #rules, 1, -1 do
			if pred(rules[i]) then table.remove(rules, i) end
		end
	end
	local function is_adblock(r) return r.type == "RULE-SET" and r.payload == "adblock" end
	local function is_addomain(r) return r.type == "DOMAIN-SUFFIX" and r.payload == "adservice.google.com" end
	local LAN_PAYLOADS = { ["local"] = true, ["127.0.0.0/8"] = true, ["10.0.0.0/8"] = true,
		["172.16.0.0/12"] = true, ["192.168.0.0/16"] = true, ["169.254.0.0/16"] = true,
		["fc00::/7"] = true, ["fe80::/10"] = true }
	local function is_lan(r)
		if r.type == "DOMAIN-SUFFIX" and r.payload == "local" then return true end
		return (r.type == "IP-CIDR" or r.type == "IP-CIDR6") and LAN_PAYLOADS[r.payload] == true
	end
	if g.adblock then
		if not contains(is_adblock) then table.insert(rules, 1, { type = "RULE-SET", payload = "adblock", target = "REJECT" }) end
	else
		drop_if(is_adblock)
	end
	if g.ad_domain then
		if not contains(is_addomain) then insert_before_match({ type = "DOMAIN-SUFFIX", payload = "adservice.google.com", target = "REJECT" }) end
	else
		drop_if(is_addomain)
	end
	local LAN_DEFAULTS = {
		{ "DOMAIN-SUFFIX", "local" },
		{ "IP-CIDR", "127.0.0.0/8" }, { "IP-CIDR", "10.0.0.0/8" }, { "IP-CIDR", "172.16.0.0/12" },
		{ "IP-CIDR", "192.168.0.0/16" }, { "IP-CIDR", "169.254.0.0/16" },
		{ "IP-CIDR6", "fc00::/7" }, { "IP-CIDR6", "fe80::/10" },
	}
	if g.lan_direct then
		for _, d in ipairs(LAN_DEFAULTS) do
			local found = false
			for _, r in ipairs(rules) do
				if r.type == d[1] and r.payload == d[2] then found = true end
			end
			if not found then
				insert_before_match({ type = d[1], payload = d[2], target = "DIRECT", no_resolve = (d[1] ~= "DOMAIN-SUFFIX") })
			end
		end
	else
		drop_if(is_lan)
	end

	d.rules = rules

	if g.game_direct and (#g.game_direct_sets == 0 or fv("game_reset") ~= nil) then
		g.game_direct_sets = (g.game_direct_mode == "keyword") and core.keyword_rows() or core.geosite_rows()
	end

	core.save(d)
	return "Rules & DNS disimpan.", nil
end

local function do_general_save(d)
	local g = d.general
	g.tcp_concurrent = is_checked("u_tcp_concurrent")
	g.unified_delay = is_checked("u_unified_delay")
	g.store_selected = is_checked("u_store_selected")
	g.store_fake_ip = is_checked("u_store_fake_ip")
	g.sniffer = is_checked("u_sniffer")
	g.ip_version = fv("u_ip_version") or ""
	core.save(d)
	return "Pengaturan umum disimpan.", nil
end

local function set_active_config(path)
	path = tostring(path or "")
	if not path:match("^[%w%._%-/]+$") then return false, "Path config tidak valid." end
	sys.call("uci set openclash.config.config_path='" .. path .. "'")
	sys.call("uci commit openclash")
	sys.call("touch " .. path)
	sys.call("/etc/init.d/openclash restart >/dev/null 2>&1")
	return true
end

local function do_generate(d)
	local sel = { accounts = {}, bugs = {}, methods = {}, protocols = {} }
	for _, a in ipairs(d.accounts) do
		if is_checked("sel_acc_" .. a.slug) then sel.accounts[a.slug] = true end
	end
	for _, b in ipairs(d.bugs) do
		if is_checked("sel_bug_" .. b.slug) then sel.bugs[b.slug] = true end
	end
	for _, m in ipairs(core.METHODS) do
		if is_checked("sel_meth_" .. m) then sel.methods[m] = true end
	end
	for _, p in ipairs(core.PROTOS) do
		if is_checked("sel_proto_" .. p) then sel.protocols[p] = true end
	end

	local filename = core.trim(fv("filename"))
	filename = filename:gsub("%.yaml$", "")
	if filename == "" then filename = "config-generator" end
	if not filename:match("^[%w%._%-]+$") then
		return nil, "Nama file hanya boleh huruf, angka, titik, minus, underscore."
	end
	local outpath = CONFDIR .. "/" .. filename .. ".yaml"

	local yaml, errors = core.build(d, sel)
	if not yaml then
		local msg = "Gagal generate:"
		for _, e in ipairs(errors or {}) do msg = msg .. " " .. e end
		return nil, msg
	end

	if fv("do") == "preview" then
		return nil, nil, yaml
	end

	core.save(d)
	if not fs.stat(CONFDIR) then
		fs.mkdirr(CONFDIR)
	end
	fs.writefile(outpath, yaml)
	core.write_accounts_conf(d)

	d.state.last_file = filename .. ".yaml"
	if is_checked("activate") then
		local prev = (sys.exec("uci -q get openclash.config.config_path") or ""):gsub("%s+$", "")
		local ok, err = set_active_config(outpath)
		if ok then
			if prev ~= "" then d.state.previous_active = prev end
			core.save(d)
			return "Config " .. filename .. ".yaml digenerate dan diaktifkan. OpenClash di-restart.", nil
		end
		return nil, err or "Gagal mengaktifkan config."
	end
	core.save(d)
	return "Config " .. filename .. ".yaml digenerate: " .. outpath, nil
end

local function do_rollback(d)
	local prev = d.state.previous_active
	if not prev or prev == "" or not fs.access(prev) then
		return nil, "Tidak ada config sebelumnya untuk dikembalikan."
	end
	local cur = (sys.exec("uci -q get openclash.config.config_path") or ""):gsub("%s+$", "")
	local ok, err = set_active_config(prev)
	if not ok then return nil, err end
	d.state.previous_active = cur
	core.save(d)
	return "Config dikembalikan ke " .. prev .. ".", nil
end

-- ---------------------------------------------------------------------------
-- rendering helpers
-- ---------------------------------------------------------------------------

local CUR_TAB = "generate"

local function form_open(action, cls)
	return '<form method="post" action="" class="og-form' .. (cls and (" " .. cls) or "") .. '" style="margin:0">'
		.. '<input type="hidden" name="tab" value="' .. esc(CUR_TAB) .. '" />'
		.. '<input type="hidden" name="action" value="' .. esc(action) .. '" />'
end

local function msg_block(msg, err)
	local out = {}
	if msg and msg ~= "" then
		out[#out + 1] = '<div class="og-flash og-ok">' .. esc(msg) .. '</div>'
	end
	if err and err ~= "" then
		out[#out + 1] = '<div class="og-flash og-err">' .. esc(err) .. '</div>'
	end
	return table.concat(out, "\n")
end

local function field_row(label, name, value, hint, typ)
	typ = typ or "text"
	return '<div class="cbi-value"><label class="cbi-value-title" for="' .. name .. '">' .. esc(label) .. '</label>'
		.. '<div class="cbi-value-field"><input class="cbi-input-text" type="' .. typ .. '" name="' .. name .. '" id="' .. name .. '" value="' .. esc(value) .. '" />'
		.. (hint and ('<div class="cbi-value-description">' .. esc(hint) .. '</div>') or '')
		.. '</div></div>'
end

local function select_row(label, name, options, value)
	local out = { '<div class="cbi-value"><label class="cbi-value-title" for="' .. name .. '">' .. esc(label) .. '</label><div class="cbi-value-field">' }
	out[#out + 1] = '<select class="cbi-input-select" name="' .. name .. '" id="' .. name .. '">'
	for _, opt in ipairs(options) do
		local v, t = opt[1], opt[2] or opt[1]
		out[#out + 1] = '<option value="' .. esc(v) .. '"' .. (value == v and ' selected="selected"' or '') .. '>' .. esc(t) .. '</option>'
	end
	out[#out + 1] = '</select></div></div>'
	return table.concat(out)
end

local function checkbox(label, name, value, checked, extra)
	local cls = (extra and (" " .. extra) or "")
	return '<label><input type="checkbox"' .. (cls ~= "" and (' class="' .. cls .. '"') or '') .. ' name="' .. name .. '" value="' .. esc(value) .. '"'
		.. (checked and ' checked="checked"' or '') .. ' />' .. esc(label) .. '</label>'
end

local function button(label, name, value, css)
	return '<button type="submit" class="btn ' .. (css or "cbi-button cbi-button-apply") .. '" name="' .. name .. '" value="' .. esc(value) .. '">' .. esc(label) .. '</button>'
end

local function link_button(label, href, css)
	return '<a class="btn ' .. (css or "cbi-button") .. '" href="' .. href .. '">' .. esc(label) .. '</a>'
end

-- ---------------------------------------------------------------------------
-- page sections
-- ---------------------------------------------------------------------------

local function render_tab_generate(d, preview)
	local H = {}
	local function add(s) H[#H + 1] = s end

	add('<div class="cbi-section"><h3>Preset</h3>')
	add('<div class="cbi-section-descr">Preset mengisi ceklis grup, rules, DNS, dan umum. Setelah itu semua bagian tetap bisa diedit.</div>')
	add(form_open("preset"))
	add('<div class="og-actions">')
	local presets = {
		{ "STANDAR", "STANDAR (SEKARANG)" },
		{ "POLOSAN", "POLOSAN" },
		{ "FALLBACK2", "FALLBACK 2 AKUN" },
		{ "LB2", "LOAD-BALANCE 2 AKUN" },
		{ "AUTOTEST", "AUTO-TEST" },
		{ "FALLBACKBUG", "FALLBACK BUG" },
		{ "GAMEDIRECT", "GAME DIRECT" },
		{ "MULTIMETODE", "MULTI-METODE" },
	}
	for _, p in ipairs(presets) do
		add(button(p[2], "preset_name", p[1], "cbi-button cbi-button-apply"))
	end
	add('</div></form></div>')

	add('<div class="cbi-section"><h3>Generate</h3>')
	add(form_open("generate"))
	add('<div class="og-grid">')

	add('<div>')
	add('<div class="og-label">Akun</div><div class="og-checks">')
	for _, a in ipairs(d.accounts) do
		add(checkbox(a.name .. " (" .. a.slug .. ")", "sel_acc_" .. a.slug, "1", true))
	end
	add('</div>')
	add('<div class="og-label">Metode</div><div class="og-checks">')
	for _, m in ipairs(core.METHODS) do
		add(checkbox(m, "sel_meth_" .. m, "1", true))
	end
	add('</div>')
	add('<div class="og-label">Protokol</div><div class="og-checks">')
	for _, p in ipairs(core.PROTOS) do
		add(checkbox(core.PROTO_TAG[p], "sel_proto_" .. p, "1", true))
	end
	add('</div>')
	add('</div>')

	add('<div>')
	add('<div class="og-label">Bug <button type="button" class="btn cbi-button" style="margin-left:.5rem" onclick=\'var c=document.querySelectorAll("input.og-bugchk");var on=false;for(var i=0;i<c.length;i++){if(!c[i].checked){on=true;break}}for(var i=0;i<c.length;i++){c[i].checked=on}\'>Toggle semua</button></div>')
	add('<div class="og-picklist">')
	for _, b in ipairs(d.bugs) do
		add(checkbox(b.name .. " (" .. (b.methods or {})[1] .. ")", "sel_bug_" .. b.slug, "1", true, "og-bugchk"))
	end
	add('</div>')
	add('</div>')

	add('</div>')

	add(field_row("Nama file config", "filename", d.state.last_file and d.state.last_file:gsub("%.yaml$", "") or "config-generator", "Tanpa .yaml. Ditulis ke /etc/openclash/config/"))
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks">'
		.. checkbox("Set aktif + restart OpenClash", "activate", "1", false) .. '</div></div></div>')
	add('<div class="og-actions">')
	add('<button type="submit" class="btn cbi-button" name="do" value="preview">Preview</button>')
	add('<button type="submit" class="btn cbi-button cbi-button-apply" name="do" value="generate">Generate</button>')
	add('</div></form>')

	add('<div class="og-actions">')
	if d.state.last_file and d.state.last_file ~= "" then
		add('<span>Config terakhir: <a href="?tab=generate&action=download&name=' .. esc(d.state.last_file) .. '">' .. esc(d.state.last_file) .. '</a></span>')
	end
	add('</div>')
	add(form_open("rollback"))
	add('<div class="og-actions">' .. button("Kembalikan config sebelumnya", "submit", "1", "cbi-button") .. '</div></form>')

	if preview and preview ~= "" then
		add('<h4>Preview YAML</h4>')
		add('<textarea class="og-preview" readonly="readonly">' .. esc(preview) .. '</textarea>')
	end
	add('</div>')
	return table.concat(H, "\n")
end

local function render_accounts(d, edit_slug)
	local H = {}
	local function add(s) H[#H + 1] = s end

	if edit_slug then
		local a = {}
		for _, row in ipairs(d.accounts) do
			if row.slug == edit_slug then a = row end
		end
		add('<div class="cbi-section"><h3>Akun: ' .. esc(a.name or "(baru)") .. '</h3>')
		add(form_open("account_save"))
		add('<input type="hidden" name="a_slug" value="' .. esc(a.slug or "") .. '" />')
		add(field_row("Nama", "a_name", a.name))
		add(field_row("Server (mode SNI)", "a_server", a.server, "Host server untuk mode SNI dan Host header."))
		add(field_row("Nama TLS mode WS", "a_ws_tls_name", a.ws_tls_name, "SNI/Host untuk mode WS."))
		add(field_row("Suffix wildcard", "a_wildcard_suffix", a.wildcard_suffix, "Ditempel ke alamat bug untuk mode Wildcard."))
		add(field_row("Credential", "a_credential", a.credential, "Password Trojan / uuid VLESS-VMess."))
		add('<div class="og-grid">')
		add(field_row("Port", "a_port", a.port))
		add(field_row("Aktif sampai", "a_expires", a.expires, "Tanggal bebas, mis. 2027-03-01."))
		add('</div>')
		add(field_row("Catatan", "a_note", a.note))
		add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks"><input type="hidden" name="a_enabled" value="0" />'
			.. checkbox("Aktif", "a_enabled", "1", a.enabled ~= false) .. '</div></div></div>')
		add('<div class="og-actions">')
		add(button("Simpan Akun", "submit", "1"))
		add(link_button("Batal", build_url("tab=account")))
		add('</div></form></div>')
	end

	add('<div class="cbi-section"><h3>Akun</h3>')
	add('<div class="og-table-wrap"><table class="table cbi-section-table"><tr class="tr cbi-section-table-titles anonymous">')
	for _, h in ipairs({ "Nama", "Server", "WS TLS", "Suffix", "Credential", "Port", "Catatan", "Aktif s/d", "Aksi" }) do
		add('<th class="th cbi-section-table-cell">' .. h .. '</th>')
	end
	add('</tr>')
	for _, a in ipairs(d.accounts) do
		add('<tr class="tr">')
		add('<td class="td">' .. esc(a.name) .. '</td>')
		add('<td class="td">' .. esc(a.server) .. '</td>')
		add('<td class="td">' .. esc(a.ws_tls_name) .. '</td>')
		add('<td class="td">' .. esc(a.wildcard_suffix) .. '</td>')
		add('<td class="td">' .. esc((a.credential or ""):sub(1, 12)) .. '…</td>')
		add('<td class="td">' .. esc(a.port) .. '</td>')
		add('<td class="td">' .. esc(a.note) .. '</td>')
		add('<td class="td">' .. esc(a.expires) .. '</td>')
		add('<td class="td og-nowrap">')
		add(link_button("Edit", build_url("tab=account&edit=account&slug=" .. esc(a.slug))))
		add(' ')
		add(form_open("account_dup", "og-inline") .. '<input type="hidden" name="slug" value="' .. esc(a.slug) .. '" /><button class="btn cbi-button" type="submit">Duplikat</button></form> ')
		add(form_open("account_delete", "og-inline") .. '<input type="hidden" name="slug" value="' .. esc(a.slug) .. '" /><button class="btn cbi-button cbi-button-remove" type="submit">Hapus</button></form>')
		add('</td></tr>')
	end
	add('</table></div>')
	add('<div class="og-actions">')
	add(link_button("+ Tambah Akun", build_url("tab=account&edit=account"), "cbi-button cbi-button-add"))
	add('</div></div>')
	return table.concat(H, "\n")
end

local LIVE_JS = [==[
(function(){
  var el = document.getElementById('og-live-config');
  if(!el) return;
  var cfg;
  try { cfg = JSON.parse(el.textContent); } catch(e) { return; }
  function trim(v){ return String(v==null?'':v).trim(); }
  function normList(a, lower){
    var o = [];
    if(!Array.isArray(a)) return o;
    for(var i=0;i<a.length;i++){
      var s = trim(a[i]);
      if(lower) s = s.toLowerCase();
      if(s && o.indexOf(s)<0) o.push(s);
    }
    return o;
  }
  function sameSet(a,b){
    if(a.length!==b.length) return false;
    for(var i=0;i<a.length;i++){ if(b.indexOf(a[i])<0) return false; }
    return true;
  }
  function key(n,a){ return trim(n)+'|'+trim(a); }
  var byKey={}, byRid={}, bySlug={};
  (cfg.bugs||[]).forEach(function(b){
    byKey[key(b.name,b.address)] = b;
    if(b.rid) byRid[b.rid] = b;
    if(b.slug) bySlug[b.slug] = b;
  });
  function analyze(data){
    var cards = (data && Array.isArray(data.cards)) ? data.cards : [];
    var added=0, updated=0;
    cards.forEach(function(c){
      if(!c || typeof c!=='object') return;
      var status = trim(c.status||'active').toLowerCase();
      if(status && status!=='active') return;
      var name = trim(c.name), address = trim(c.address);
      var id = trim(c.id) || (name.toLowerCase().replace(/[^a-z0-9]+/g,'') || 'item');
      var methods = normList(c.methods,false), protos = normList(c.protocols,true);
      if(!name || !address || !methods.length || !protos.length) return;
      var local = byRid[id] || byKey[key(name,address)] || (function(){
        var sb = bySlug[id];
        return (sb && trim(sb.name)===name) ? sb : null;
      })();
      if(!local){ added++; return; }
      var lm=normList(local.methods,false), lp=normList(local.protocols,true);
      if(trim(local.name)!==name || trim(local.address)!==address || !sameSet(lm,methods) || !sameSet(lp,protos)) updated++;
    });
    return { added: added, updated: updated, version: Number(data && data.version)||0, data: data };
  }
  var badge = document.getElementById('og-bug-badge');
  var banner = document.getElementById('og-bug-banner');
  var bannerText = document.getElementById('og-bug-banner-text');
  var statusEl = document.getElementById('og-live-status');
  var form = document.getElementById('og-live-form');
  var payload = document.getElementById('og-live-payload');
  var btn = document.getElementById('og-live-btn');
  function render(info){
    var total = info.added + info.updated;
    if(badge){
      if(info.added>0){ badge.textContent = info.added + ' baru'; badge.hidden = false; }
      else if(info.updated>0){ badge.textContent = 'update'; badge.hidden = false; }
      else { badge.hidden = true; }
    }
    if(banner && bannerText){
      if(total>0){
        var parts = [];
        if(info.added>0) parts.push(info.added + ' bug baru');
        if(info.updated>0) parts.push(info.updated + ' bug diperbarui');
        bannerText.textContent = 'Ada ' + parts.join(' dan ') + ' di katalog GitHub. Klik Update Bug untuk menyinkronkan.';
        banner.hidden = false;
      } else { banner.hidden = true; }
    }
    if(statusEl){
      var s = 'Remote v' + info.version + ' \u00b7 Terakhir sinkron: ' + (cfg.lastSync || 'belum pernah');
      if(total>0) s += ' \u00b7 ' + info.added + ' baru, ' + info.updated + ' update';
      statusEl.textContent = s;
    }
  }
  function fetchJson(url){
    return new Promise(function(resolve, reject){
      var done = false;
      var timer = setTimeout(function(){ if(!done){ done = true; reject(new Error('timeout')); } }, 7000);
      fetch(url, { cache: 'no-store' }).then(function(r){
        if(!r.ok) throw new Error('HTTP ' + r.status);
        return r.json();
      }).then(function(j){
        if(!done){ done = true; clearTimeout(timer); resolve(j); }
      }).catch(function(e){
        if(!done){ done = true; clearTimeout(timer); reject(e); }
      });
    });
  }
  function loadRemote(){
    var urls = cfg.urls || [];
    return new Promise(function(resolve, reject){
      if(!urls.length){ reject(new Error('no url')); return; }
      var i = 0;
      function next(){
        if(i >= urls.length){ reject(new Error('offline')); return; }
        fetchJson(urls[i++]).then(resolve).catch(next);
      }
      next();
    });
  }
  var remote = null;
  if(badge || statusEl){
    loadRemote().then(function(data){
      remote = data;
      render(analyze(data));
    }).catch(function(){
      if(statusEl) statusEl.textContent = 'Cek remote gagal (offline / GitHub diblokir) \u00b7 Terakhir sinkron: ' + (cfg.lastSync || 'belum pernah');
    });
  }
  if(form){
    form.addEventListener('submit', function(ev){
      if(payload && payload.value) return;
      ev.preventDefault();
      if(btn){ btn.disabled = true; btn.textContent = 'Mengambil...'; }
      var send = function(){
        if(payload && remote) payload.value = JSON.stringify(remote);
        form.submit();
      };
      if(remote){ send(); return; }
      loadRemote().then(function(data){ remote = data; send(); }).catch(function(){
        if(btn){ btn.disabled = false; btn.textContent = 'Update Bug'; }
        form.submit();
      });
    });
  }
})();
]==]

local COMMUNITY_JS = [==[
(function(){
  var root = document.getElementById('og-forum');
  if(!root) return;
  var repo = root.getAttribute('data-repo');
  var api = 'https://api.github.com/repos/' + repo + '/issues?state=open&labels=forum&per_page=30&sort=updated&direction=desc';
  var cacheKey = 'og.forum.v1.' + repo;
  var listEl = document.getElementById('og-forum-list');
  var statusEl = document.getElementById('og-forum-status');
  var searchEl = document.getElementById('og-forum-search');
  var chips = root.querySelectorAll('.og-chip[data-label]');
  var state = { items: [], label: '' };
  function el(tag, cls, text){ var e = document.createElement(tag); if(cls) e.className = cls; if(text != null) e.textContent = text; return e; }
  function safeUrl(u){
    return (typeof u === 'string' && u.indexOf('https://github.com/' + repo + '/issues/') === 0) ? u : ('https://github.com/' + repo + '/issues');
  }
  function fmtDate(s){
    if(!s) return '';
    var d = new Date(s);
    if(isNaN(d.getTime())) return '';
    return d.toLocaleDateString();
  }
  function readCache(){
    try {
      var raw = localStorage.getItem(cacheKey);
      if(!raw) return null;
      var o = JSON.parse(raw);
      if(o && o.ts && (Date.now() - o.ts) < 300000 && Array.isArray(o.items)) return o.items;
    } catch(e) {}
    return null;
  }
  function writeCache(items){
    try { localStorage.setItem(cacheKey, JSON.stringify({ ts: Date.now(), items: items })); } catch(e) {}
  }
  function cardText(it){ return [it.title, it.body, it.user, (it.labels || []).join(' ')].join(' ').toLowerCase(); }
  function setStatus(text){
    while(statusEl.firstChild) statusEl.removeChild(statusEl.firstChild);
    if(text) statusEl.appendChild(el('span', null, text));
  }
  function render(){
    while(listEl.firstChild) listEl.removeChild(listEl.firstChild);
    var q = (searchEl.value || '').trim().toLowerCase();
    var items = state.items.filter(function(it){
      if(state.label && (it.labels || []).indexOf(state.label) < 0) return false;
      if(q && cardText(it).indexOf(q) < 0) return false;
      return true;
    });
    if(!items.length){
      listEl.appendChild(el('div', 'og-forum-empty', state.items.length ? 'Tidak ada thread yang cocok dengan filter/pencarian.' : 'Belum ada thread di forum. Jadilah yang pertama membuat thread!'));
      return;
    }
    items.forEach(function(it){
      var item = el('div', 'og-forum-item');
      var main = el('div', 'og-forum-main');
      var title = el('a', 'og-forum-title', it.title);
      title.href = safeUrl(it.url); title.target = '_blank'; title.rel = 'noopener';
      main.appendChild(title);
      var meta = el('div', 'og-forum-meta');
      meta.appendChild(el('span', null, '#' + it.number));
      meta.appendChild(el('span', null, 'oleh ' + (it.user || '?')));
      if(it.updated) meta.appendChild(el('span', null, 'diperbarui ' + fmtDate(it.updated)));
      meta.appendChild(el('span', null, it.comments + ' balasan'));
      main.appendChild(meta);
      if(it.labels && it.labels.length){
        var labels = el('div', 'og-forum-labels');
        it.labels.forEach(function(l){ labels.appendChild(el('span', 'og-labeltag', '#' + l)); });
        main.appendChild(labels);
      }
      item.appendChild(main);
      var act = el('a', 'btn cbi-button og-forum-open', 'Buka');
      act.href = safeUrl(it.url); act.target = '_blank'; act.rel = 'noopener';
      item.appendChild(act);
      listEl.appendChild(item);
    });
  }
  function mapIssue(raw){
    var labels = (raw.labels || []).map(function(l){ return (l && typeof l === 'object') ? String(l.name || '') : String(l || ''); }).filter(Boolean);
    return {
      number: Number(raw.number) || 0,
      title: String(raw.title || ''),
      body: String(raw.body || '').slice(0, 2000),
      user: (raw.user && raw.user.login) ? String(raw.user.login) : '',
      updated: raw.updated_at || '',
      comments: Number(raw.comments) || 0,
      labels: labels,
      url: safeUrl(raw.html_url)
    };
  }
  function load(force){
    var cached = force ? null : readCache();
    if(cached){ state.items = cached; setStatus(''); render(); return; }
    setStatus('Memuat thread dari GitHub...');
    fetch(api, { cache: 'no-store', headers: { 'Accept': 'application/vnd.github+json' } }).then(function(r){
      if(!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    }).then(function(data){
      var items = (Array.isArray(data) ? data : [])
        .filter(function(raw){ return raw && !raw.pull_request; })
        .map(mapIssue);
      state.items = items;
      writeCache(items);
      setStatus('');
      render();
    }).catch(function(){
      setStatus('Gagal memuat thread dari GitHub (offline / kena rate limit API). Buka langsung di GitHub untuk melihat dan membalas thread.');
    });
  }
  chips.forEach(function(chip){
    chip.addEventListener('click', function(ev){
      ev.preventDefault();
      chips.forEach(function(c){ c.classList.remove('active'); });
      chip.classList.add('active');
      state.label = chip.getAttribute('data-label') || '';
      render();
    });
  });
  searchEl.addEventListener('input', render);
  var searchBtn = document.getElementById('og-forum-search-btn');
  if(searchBtn) searchBtn.addEventListener('click', function(ev){
    ev.preventDefault();
    var q = (searchEl.value || '').trim();
    var url = 'https://github.com/' + repo + '/issues?q=is%3Aissue+label%3Aforum' + (q ? ('+' + encodeURIComponent(q)) : '');
    window.open(url, '_blank', 'noopener');
  });
  load(false);
})();
]==]

local function render_tab_community(d)
	local repo = core.REPO
	local gh = "https://github.com/" .. repo
	local H = {}
	local function add(s) H[#H + 1] = s end
	add('<div class="cbi-section" id="og-forum" data-repo="' .. esc(repo) .. '">')
	add('<h3>Komunitas</h3>')
	add('<p class="og-forum-desc">Forum diskusi Config Generator berbasis GitHub Issues: sharing bug, metode, provider, dan request kartu baru. Buat thread atau balas langsung di GitHub; moderasi oleh admin repo.</p>')
	add('<div class="og-forum-toolbar">')
	add('<a class="btn cbi-button cbi-button-add" href="' .. gh .. '/issues/new/choose" target="_blank" rel="noopener">+ Buat Thread</a>')
	add('<a class="btn cbi-button" href="' .. gh .. '/issues?q=is%3Aissue+label%3Aforum" target="_blank" rel="noopener">Buka di GitHub</a>')
	add('<input type="text" id="og-forum-search" class="cbi-input-text" placeholder="Cari judul / isi thread..." />')
	add('<a class="btn cbi-button" id="og-forum-search-btn" href="' .. gh .. '/issues?q=is%3Aissue+label%3Aforum" target="_blank" rel="noopener">Cari di GitHub</a>')
	add('</div>')
	add('<div class="og-forum-chips">')
	for _, item in ipairs({ { "", "Semua" }, { "bug-share", "bug-share" }, { "metode", "metode" }, { "provider", "provider" }, { "request-bug", "request-bug" } }) do
		add('<a href="#" class="og-chip' .. (item[1] == "" and " active" or "") .. '" data-label="' .. esc(item[1]) .. '">' .. esc(item[2]) .. '</a>')
	end
	add('</div>')
	add('<div id="og-forum-status" class="og-forum-status"></div>')
	add('<div id="og-forum-list" class="og-forum-list"></div>')
	add('<div class="og-forum-note">Butuh akun GitHub untuk membuat thread / membalas. Jangan pernah menulis credential, password, UUID, atau data akun pribadi di forum.</div>')
	add('</div>')
	add('<script>' .. COMMUNITY_JS .. '</script>')
	return table.concat(H, "\n")
end

local BUGS_PER_PAGE = 10

local function render_bugs(d, edit_slug)
	local H = {}
	local function add(s) H[#H + 1] = s end

	if edit_slug then
		local b = {}
		for _, row in ipairs(d.bugs) do
			if row.slug == edit_slug then b = row end
		end
		local ov = b.ov or {}
		add('<div class="cbi-section"><h3>Bug: ' .. esc(b.name or "(baru)") .. '</h3>')
		add(form_open("bug_save"))
		add('<input type="hidden" name="b_slug" value="' .. esc(b.slug or "") .. '" />')
		add('<div class="og-grid">')
		add('<div>')
		add(field_row("Nama", "b_name", b.name))
		add(field_row("Alamat (domain / IP)", "b_address", b.address, "Alamat kartu dari generator."))
		add('</div><div>')
		add('<div class="cbi-value"><label class="cbi-value-title">Metode</label><div class="cbi-value-field"><div class="og-checks">')
		for _, m in ipairs(core.METHODS) do
			local on = false
			for _, x in ipairs(b.methods or {}) do if x == m then on = true end end
			add(checkbox(m, "methods", m, on))
		end
		add('</div></div></div>')
		add('<div class="cbi-value"><label class="cbi-value-title">Protokol</label><div class="cbi-value-field"><div class="og-checks">')
		for _, p in ipairs(core.PROTOS) do
			local on = false
			for _, x in ipairs(b.protocols or {}) do if x == p then on = true end end
			add(checkbox(core.PROTO_TAG[p], "protocols", p, on))
		end
		add('</div></div></div>')
		add('</div></div>')

		add('<div class="cbi-value"><label class="cbi-value-title">Batasi ke akun</label><div class="cbi-value-field"><div class="og-checks">')
		if #d.accounts == 0 then
			add('<span class="cbi-value-description">Belum ada akun.</span>')
		end
		for _, a in ipairs(d.accounts) do
			local on = false
			for _, x in ipairs(b.accounts or {}) do if x == a.slug then on = true end end
			add(checkbox(a.name, "b_accounts", a.slug, on))
		end
		add('</div><div class="cbi-value-description">Kosong = semua akun.</div></div></div>')

		add('<h4>Override (kosong = default)</h4>')
		add('<div class="og-grid">')
		add('<div>')
		add(field_row("Server", "ov_server", ov.server))
		add(field_row("SNI / servername", "ov_sni", ov.sni))
		add(field_row("Host header", "ov_host", ov.host))
		add(field_row("Path WS", "ov_path", ov.path))
		add('</div><div>')
		add(field_row("Port", "ov_port", ov.port))
		add(field_row("Cipher", "ov_cipher", ov.cipher))
		add(field_row("alterId (VMess)", "ov_alter_id", ov.alter_id))
		add('</div></div>')
		for _, item in ipairs({ { "udp", "UDP" }, { "tls", "TLS" }, { "skip_cert_verify", "Skip cert verify" } }) do
			local key, label = item[1], item[2]
			add(select_row(label, "ov_" .. key, {
				{ "", "default" },
				{ "1", "true" },
				{ "0", "false" },
			}, ov[key] or ""))
		end
		add('<div class="og-actions">')
		add(button("Simpan Bug", "submit", "1"))
		add(link_button("Batal", build_url("tab=bug")))
		add('</div></form></div>')
	end

	local total = #d.bugs
	local pages = math.max(1, math.ceil(total / BUGS_PER_PAGE))
	local p = tonumber(fv("p")) or 1
	p = math.max(1, math.min(pages, p))
	local from = (p - 1) * BUGS_PER_PAGE + 1
	local to = math.min(total, p * BUGS_PER_PAGE)

	local last_sync = d.state.bugs_updated_at or ""
	local sync_text = (last_sync ~= "") and ("Terakhir sinkron: " .. last_sync) or "Belum pernah sinkron dengan katalog GitHub."

	add('<div class="og-flash og-info" id="og-bug-banner" hidden><span id="og-bug-banner-text"></span> <button class="btn cbi-button cbi-button-apply" type="submit" form="og-live-form">Update sekarang</button></div>')
	add('<div class="cbi-section"><h3>Bug / Kartu <span class="og-count">(' .. total .. ')</span></h3>')
	add('<div class="og-actions">')
	add(link_button("+ Tambah Bug", build_url("tab=bug&edit=bug"), "cbi-button cbi-button-add"))
	add('<form id="og-live-form" method="post" action="" class="og-inline" style="margin:0">')
	add('<input type="hidden" name="tab" value="bug" />')
	add('<input type="hidden" name="action" value="bug_live_update" />')
	add('<input type="hidden" name="payload" id="og-live-payload" value="" />')
	add('<button class="btn cbi-button cbi-button-apply" type="submit" id="og-live-btn">Update Bug</button>')
	add('</form>')
	add('</div>')
	add('<div class="og-live-status" id="og-live-status">Remote: cek otomatis saat halaman dibuka &middot; ' .. esc(sync_text) .. '</div>')

	add('<div class="og-table-wrap"><table class="table cbi-section-table"><tr class="tr cbi-section-table-titles anonymous">')
	for _, h in ipairs({ "Nama", "Alamat", "Metode", "Protokol", "Akun", "Override", "Aksi" }) do
		add('<th class="th cbi-section-table-cell">' .. h .. '</th>')
	end
	add('</tr>')
	for i = from, to do
		local b = d.bugs[i]
		local ov = b.ov or {}
		local ovn = 0
		for _, k in ipairs({ "server", "sni", "host", "path", "port", "cipher", "alter_id", "udp", "tls", "skip_cert_verify" }) do
			if ov[k] and ov[k] ~= "" then ovn = ovn + 1 end
		end
		add('<tr class="tr">')
		add('<td class="td">' .. esc(b.name) .. '</td>')
		add('<td class="td">' .. esc(b.address) .. '</td>')
		add('<td class="td">' .. esc(table.concat(b.methods or {}, ", ")) .. '</td>')
		add('<td class="td">' .. esc(table.concat(b.protocols or {}, ", ")) .. '</td>')
		add('<td class="td">' .. (#(b.accounts or {}) == 0 and "semua" or esc(table.concat(b.accounts, ", "))) .. '</td>')
		add('<td class="td">' .. (ovn > 0 and (ovn .. " field") or "-") .. '</td>')
		add('<td class="td og-nowrap">')
		add(link_button("Edit", build_url("tab=bug&edit=bug&slug=" .. esc(b.slug) .. "&p=" .. p)))
		add(' ')
		add(form_open("bug_delete", "og-inline") .. '<input type="hidden" name="slug" value="' .. esc(b.slug) .. '" /><button class="btn cbi-button cbi-button-remove" type="submit">Hapus</button></form>')
		add('</td></tr>')
	end
	add('</table></div>')

	add('<div class="og-pager">')
	if p > 1 then
		add(link_button("« Prev", build_url("tab=bug&p=" .. (p - 1))))
	else
		add('<span class="btn cbi-button" style="opacity:.4;pointer-events:none">« Prev</span>')
	end
	add('<span class="og-pageinfo">Halaman ' .. p .. ' / ' .. pages .. ' &middot; ' .. from .. '-' .. to .. ' dari ' .. total .. '</span>')
	if p < pages then
		add(link_button("Next »", build_url("tab=bug&p=" .. (p + 1))))
	else
		add('<span class="btn cbi-button" style="opacity:.4;pointer-events:none">Next »</span>')
	end
	add('</div></div>')
	return table.concat(H, "\n")
end

local function render_defaults(d)
	local g = d.general
	local H = {}
	local function add(s) H[#H + 1] = s end

	add('<div class="cbi-section"><h3>Proxy Defaults</h3>')
	add(form_open("defaults_save"))
	add(field_row("Format nama proxy", "d_name_format", g.name_format,
		"Placeholder: {AKUN} {MODE} {NAMA} {PROTO}. Contoh: {MODE} - {NAMA} - {PROTO}"))
	add('<div class="og-grid">')
	add('<div>')
	add(field_row("Port default", "d_port", g.port))
	add(field_row("Path Trojan", "d_path_trojan", g.path_trojan))
	add(field_row("Path VLESS", "d_path_vless", g.path_vless))
	add(field_row("Path VMess", "d_path_vmess", g.path_vmess))
	add('</div><div>')
	add(field_row("Cipher VLESS", "d_cipher_vless", g.cipher_vless))
	add(field_row("Cipher VMess", "d_cipher_vmess", g.cipher_vmess))
	add(field_row("alterId VMess", "d_alter_id_vmess", g.alter_id_vmess))
	add('</div></div>')
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks">')
	add(checkbox("UDP", "d_udp", "1", g.udp))
	add(checkbox("TLS", "d_tls", "1", g.tls))
	add(checkbox("Skip cert verify", "d_skip_cert_verify", "1", g.skip_cert_verify))
	add('</div></div></div>')
	add('<div class="og-actions">' .. button("Simpan Default", "submit", "1") .. '</div></form></div>')

	add('<div class="cbi-section"><h3>Umum</h3>')
	add(form_open("general_save"))
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks">')
	add(checkbox("PROFILE store-selected", "u_store_selected", "1", g.store_selected))
	add(checkbox("PROFILE store-fake-ip", "u_store_fake_ip", "1", g.store_fake_ip))
	add(checkbox("TCP-CONCURRENT", "u_tcp_concurrent", "1", g.tcp_concurrent))
	add(checkbox("UNIFIED-DELAY", "u_unified_delay", "1", g.unified_delay))
	add(checkbox("SNIFFER", "u_sniffer", "1", g.sniffer))
	add('</div></div></div>')
	add(select_row("IP-VERSION", "u_ip_version", {
		{ "", "(tidak diset)" }, { "ipv4-prefer" }, { "ipv6-prefer" }, { "ipv4" }, { "ipv6" }, { "dual" },
	}, g.ip_version or ""))
	add('<div class="og-actions">' .. button("Simpan Umum", "submit", "1") .. '</div></form></div>')
	return table.concat(H, "\n")
end

local function render_groups(d)
	local fl = d.flags
	local H = {}
	local function add(s) H[#H + 1] = s end

	add('<div class="cbi-section"><h3>Grup</h3>')
	add(form_open("groups_save"))
	add('<div class="cbi-value"><label class="cbi-value-title">Fitur grup</label><div class="cbi-value-field"><div class="og-checks">')
	add(checkbox("Grup per bug (BUG - nama)", "fl_group_bug", "1", fl.group_bug))
	add(checkbox("Pilih per metode (MODE - WS/SNI/Wildcard)", "fl_group_mode", "1", fl.group_mode))
	add(checkbox("AUTO - Tercepat (url-test)", "fl_url_test", "1", fl.url_test))
	add(checkbox("AUTO - Cadangan (fallback)", "fl_fallback", "1", fl.fallback))
	add(checkbox("AUTO - Bagi Rata (load-balance)", "fl_load_balance", "1", fl.load_balance))
	add(checkbox("SEMUA - Pilih Manual (select)", "fl_select", "1", fl.select))
	add(checkbox("PILIH DI SINI (target MATCH)", "fl_manual_select", "1", fl.manual_select))
	add('</div></div></div>')
	add(select_row("Tipe grup per bug", "fl_bug_group_type", {
		{ "load-balance" }, { "fallback" }, { "select" }, { "url-test" },
	}, fl.bug_group_type))

	local rows = {}
	for _, grp in ipairs(d.groups or {}) do rows[#rows + 1] = grp end
	rows[#rows + 1] = { name = "", type = "select" }
	rows[#rows + 1] = { name = "", type = "select" }
	add('<input type="hidden" name="g_rows" value="' .. #rows .. '" />')
	add('<div class="og-table-wrap"><table class="table cbi-section-table og-wide-table"><tr class="tr cbi-section-table-titles anonymous">')
	for _, h in ipairs({ "Nama", "Tipe", "Strategy", "URL", "Interval", "Timeout", "Tolerance", "Lazy", "Anggota", "Hapus" }) do
		add('<th class="th cbi-section-table-cell">' .. h .. '</th>')
	end
	add('</tr>')
	for i, grp in ipairs(rows) do
		add('<tr class="tr">')
		add('<td class="td"><input class="cbi-input-text" name="g_name_' .. i .. '" value="' .. esc(grp.name) .. '" /></td>')
		add('<td class="td"><select class="cbi-input-select" name="g_type_' .. i .. '">')
		for _, t in ipairs(core.GROUP_TYPES) do
			add('<option value="' .. t .. '"' .. (grp.type == t and ' selected="selected"' or '') .. '>' .. t .. '</option>')
		end
		add('</select></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_strategy_' .. i .. '" value="' .. esc(grp.strategy or "") .. '" /></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_url_' .. i .. '" value="' .. esc(grp.url or "") .. '" /></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_interval_' .. i .. '" value="' .. esc(grp.interval or "") .. '" /></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_timeout_' .. i .. '" value="' .. esc(grp.timeout or "") .. '" /></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_tolerance_' .. i .. '" value="' .. esc(grp.tolerance or "") .. '" /></td>')
		add('<td class="td"><input type="checkbox" name="g_lazy_' .. i .. '" value="1"' .. (grp.lazy and ' checked="checked"' or '') .. ' /></td>')
		add('<td class="td"><input class="cbi-input-text" name="g_members_' .. i .. '" value="' .. esc(table.concat(grp.members or {}, ", ")) .. '" /></td>')
		add('<td class="td"><input type="checkbox" name="g_del_' .. i .. '" value="1" /></td>')
		add('</tr>')
	end
	add('</table></div>')
	add('<div class="cbi-value-description">Anggota dipisah koma. Token: @BUG, @BUG:WS, @AKUN:slug, @PROXIES.</div>')
	add('<div class="og-actions">' .. button("Simpan Grup", "submit", "1") .. '</div></form></div>')
	return table.concat(H, "\n")
end

local function render_rules_dns(d)
	local g = d.general
	local H = {}
	local function add(s) H[#H + 1] = s end

	add('<div class="cbi-section"><h3>Rules &amp; DNS</h3>')
	add(form_open("rules_save"))

	add('<h4>DNS</h4>')
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks">')
	add(checkbox("DNS ENABLE", "dns_enable", "1", g.dns_enable))
	add(checkbox("FAKE-IP", "dns_fake_ip", "1", g.fake_ip))
	add('</div></div></div>')
	add('<div class="og-grid">')
	add('<div>')
	add(field_row("Nameserver", "dns_nameserver", table.concat(g.nameserver, ", "), "Pisah koma."))
	add(field_row("Fallback", "dns_fallback", table.concat(g.fallback, ", "), "Pisah koma."))
	add(field_row("Fake-IP filter", "dns_fake_ip_filter", table.concat(g.fake_ip_filter, ", "), "Pisah koma."))
	add('</div><div>')
	add(field_row("Proxy server nameserver", "dns_proxy_server_nameserver", table.concat(g.proxy_server_nameserver, ", "), "Resolusi hostname server proxy."))
	add(field_row("Fake-IP range", "dns_fake_ip_range", g.fake_ip_range))
	add('</div></div>')

	add('<h4>Rules</h4>')
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks">')
	add(checkbox("ADBLOCK", "rule_adblock", "1", g.adblock))
	add(checkbox("AD DOMAIN", "rule_ad_domain", "1", g.ad_domain))
	add(checkbox("LAN DIRECT", "rule_lan_direct", "1", g.lan_direct))
	add(checkbox("GAME DIRECT", "rule_game_direct", "1", g.game_direct))
	add('</div></div></div>')
	add(select_row("Mode GAME DIRECT", "game_direct_mode", {
		{ "geosite" }, { "keyword" },
	}, g.game_direct_mode or "geosite"))
	add('<div class="cbi-value"><div class="cbi-value-field"><div class="og-checks"><label><input type="checkbox" name="game_reset" value="1" /> isi ulang rules game saat simpan</label></div></div></div>')

	local rows = {}
	for _, r in ipairs(d.rules or {}) do rows[#rows + 1] = r end
	rows[#rows + 1] = { type = "DOMAIN-SUFFIX" }
	rows[#rows + 1] = { type = "DOMAIN-KEYWORD" }
	add('<input type="hidden" name="r_rows" value="' .. #rows .. '" />')
	add('<div class="og-table-wrap"><table class="table cbi-section-table"><tr class="tr cbi-section-table-titles anonymous">')
	for _, h in ipairs({ "Tipe", "Payload", "Target", "no-resolve", "Hapus" }) do
		add('<th class="th cbi-section-table-cell">' .. h .. '</th>')
	end
	add('</tr>')
	for i, r in ipairs(rows) do
		add('<tr class="tr">')
		add('<td class="td"><select class="cbi-input-select" name="r_type_' .. i .. '">')
		for _, t in ipairs(core.RULE_TYPES) do
			add('<option value="' .. t .. '"' .. (r.type == t and ' selected="selected"' or '') .. '>' .. t .. '</option>')
		end
		add('</select></td>')
		add('<td class="td"><input class="cbi-input-text" name="r_payload_' .. i .. '" value="' .. esc(r.payload or "") .. '" /></td>')
		add('<td class="td"><input class="cbi-input-text" name="r_target_' .. i .. '" value="' .. esc(r.target or "") .. '" /></td>')
		add('<td class="td"><input type="checkbox" name="r_nr_' .. i .. '" value="1"' .. (r.no_resolve and ' checked="checked"' or '') .. ' /></td>')
		add('<td class="td"><input type="checkbox" name="r_del_' .. i .. '" value="1" /></td>')
		add('</tr>')
	end
	add('</table></div>')
	add('<div class="og-actions">' .. button("Simpan Rules & DNS", "submit", "1") .. '</div></form></div>')
	return table.concat(H, "\n")
end

-- ---------------------------------------------------------------------------
-- controller
-- ---------------------------------------------------------------------------

function index()
	entry({"admin", "services", "generator"}, call("action_page"), _("Config Generator"), 90).leaf = true
	entry({"admin", "services", "generator", "download"}, call("action_download")).leaf = true
end

function action_download()
	local name = fv("name") or ""
	if not name:match("^[%w%._%-]+%.yaml$") then
		http.status(400, "Bad Request")
		http.write("Nama file tidak valid.")
		return
	end
	local path = CONFDIR .. "/" .. name
	if not fs.access(path) then
		http.status(404, "Not Found")
		http.write("File tidak ada.")
		return
	end
	http.header("Content-Disposition", 'attachment; filename="' .. name .. '"')
	http.prepare_content("application/x-yaml")
	http.write(fs.readfile(path))
end

function action_page()
	local body = http.content() or ""
	POST = (#body > 0) and parse_multimap(body) or {}
	local d = core.load()
	local msg = fv("msg")
	local err = fv("err")
	local preview = nil

	local action = fv("action")
	if action == "preset" then
		msg, err = do_preset(d)
	elseif action == "account_save" then
		msg, err = do_account_save(d)
	elseif action == "account_delete" then
		msg, err = do_account_delete(d)
	elseif action == "account_dup" then
		msg, err = do_account_dup(d)
	elseif action == "bug_save" then
		msg, err = do_bug_save(d)
	elseif action == "bug_delete" then
		msg, err = do_bug_delete(d)
	elseif action == "bug_live_update" then
		msg, err = do_bug_live_update(d)
	elseif action == "defaults_save" then
		msg, err = do_defaults_save(d)
	elseif action == "groups_save" then
		msg, err = do_groups_save(d)
	elseif action == "rules_save" then
		msg, err = do_rules_save(d)
	elseif action == "general_save" then
		msg, err = do_general_save(d)
	elseif action == "generate" then
		local m, e, p = do_generate(d)
		msg, err, preview = m, e, p
	elseif action == "rollback" then
		msg, err = do_rollback(d)
	end

	if action and action ~= "" and action ~= "generate" then
		d = core.load()
	end

	local edit = fv("edit")
	local edit_slug = fv("slug") or ""

	local tab = fv("tab")
	if not tab or tab == "" then
		if edit == "account" then
			tab = "account"
		elseif edit == "bug" then
			tab = "bug"
		else
			tab = "generate"
		end
	end
	local valid_tabs = { generate = true, account = true, bug = true, group = true, rules = true, defaults = true, community = true }
	if not valid_tabs[tab] then tab = "generate" end
	CUR_TAB = tab

	local tabs = {
		{ "generate", "GENERATE" },
		{ "account", "ACCOUNT" },
		{ "bug", 'BUG <span class="og-badge" id="og-bug-badge" hidden></span>' },
		{ "group", "GROUP" },
		{ "rules", "RULES & DNS" },
		{ "defaults", "DEFAULTS" },
		{ "community", "KOMUNITAS" },
	}

	local active = (sys.exec("uci -q get openclash.config.config_path") or ""):gsub("%s+$", "")
	local active_name = active:match("[^/]+$") or "-"

	local H = {}
	local function add(s) H[#H + 1] = s end
	add('<div class="cbi-map"><h2>Config Generator</h2>')
	add('<div class="og-summary">'
		.. '<span>Config aktif: <b>' .. esc(active_name) .. '</b></span>'
		.. '<span>Akun: <b>' .. #d.accounts .. '</b></span>'
		.. '<span>Bug: <b>' .. #d.bugs .. '</b></span>'
		.. '<span>Rules: <b>' .. #d.rules .. '</b></span>'
		.. '</div>')
	add(msg_block(msg, err))

	add('<ul class="cbi-tabmenu og-tabs">')
	for _, t in ipairs(tabs) do
		local cls = (t[1] == tab) and "cbi-tab" or "cbi-tab-disabled"
		add('<li class="' .. cls .. '"><a href="' .. build_url("tab=" .. t[1]) .. '">' .. t[2] .. '</a></li>')
	end
	add('</ul>')

	add('<div class="cbi-tabcontainer og-tabcontent">')
	if tab == "generate" then
		add(render_tab_generate(d, preview))
	elseif tab == "account" then
		add(render_accounts(d, (edit == "account") and edit_slug or nil))
	elseif tab == "bug" then
		add(render_bugs(d, (edit == "bug") and edit_slug or nil))
	elseif tab == "group" then
		add(render_groups(d))
	elseif tab == "rules" then
		add(render_rules_dns(d))
	elseif tab == "defaults" then
		add(render_defaults(d))
	elseif tab == "community" then
		add(render_tab_community(d))
	end
	add('</div>')

	local live = {
		repo = core.REPO,
		urls = core.BUGS_URLS,
		version = tonumber(d.state.bugs_version) or 0,
		lastSync = d.state.bugs_updated_at or "",
		bugs = {},
	}
	for _, b in ipairs(d.bugs) do
		live.bugs[#live.bugs + 1] = {
			slug = b.slug or "",
			rid = b.remote_id or "",
			name = b.name or "",
			address = b.address or "",
			methods = b.methods or {},
			protocols = b.protocols or {},
		}
	end
	local live_cfg = jsonc.stringify(live):gsub("</", "<\\/")
	add('<script type="application/json" id="og-live-config">' .. live_cfg .. '</script>')
	add('<script>' .. LIVE_JS .. '</script>')
	add('<div class="og-cta"><span>Config Generator &mdash; <a href="https://github.com/imcholis/config-generator-openwrt" target="_blank" rel="noopener">github.com/imcholis/config-generator-openwrt</a></span><span class="og-cta-note">For educational purposes only</span></div>')
	add('</div>')

	tpl.render("generator/index", { body = table.concat(H, "\n") })
end
