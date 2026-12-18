-- Core Config Generator: data, seeding, preset, dan pembentukan YAML.
-- Dipakai oleh luci.controller.generator.

local fs = require "nixio.fs"
local jsonc = require "luci.jsonc"

local M = {}

M.DIR = "/etc/openclash/generator"
M.DATA = M.DIR .. "/data.json"
M.ACCOUNTS = M.DIR .. "/accounts.conf"
M.CONFDIR = "/etc/openclash/config"

M.REPO = "imcholis/config-generator-openwrt"
M.BUGS_URLS = {
	"https://raw.githubusercontent.com/" .. M.REPO .. "/main/bugs/cards.json",
	"https://cdn.jsdelivr.net/gh/" .. M.REPO .. "@main/bugs/cards.json",
}
M.METHODS = { "WS", "SNI", "Wildcard" }
M.PROTOS = { "trojan", "vless", "vmess" }
M.PROTO_TAG = { trojan = "Trojan", vless = "Vless", vmess = "VMess" }
M.GROUP_TYPES = { "select", "url-test", "fallback", "load-balance", "relay" }

M.RENAMES = {
	["MANUAL-SELECT"] = "PILIH DI SINI",
	["URLTEST"] = "AUTO - Tercepat",
	["FALLBACK"] = "AUTO - Cadangan",
	["LOAD-BALANCE"] = "AUTO - Bagi Rata",
	["SELECT"] = "SEMUA - Pilih Manual",
}
M.RULE_TYPES = {
	"RULE-SET", "DOMAIN", "DOMAIN-SUFFIX", "DOMAIN-KEYWORD", "GEOSITE", "GEOIP",
	"IP-CIDR", "IP-CIDR6", "SRC-IP-CIDR", "DST-PORT", "SRC-PORT", "PROCESS-NAME", "MATCH",
}

local SEED_CARDS = {
	{ "WS", "Cloudfront", "13.249.231.84" },
	{ "WS", "MobileLegend", "cdn.aihelp.net" },
	{ "WS", "Facebook", "investor.fb.com" },
	{ "WS", "Catchplay", "support-id.catchplay.com" },
	{ "WS", "Whatsapp", "104.18.1.196" },
	{ "WS", "SHOPEE", "cf.shopee.co.id.sea-sw.swiftserve.com" },
	{ "WS", "LINE", "104.18.214.235" },
	{ "SNI", "RuangguruAds", "ads.ruangguru.com" },
	{ "SNI", "GoogleMaps", "maps.gstatic.com" },
	{ "SNI", "Microsoft", "teams.microsoft.com" },
	{ "SNI", "INSTAGRAM", "static.cdninstagram.com" },
	{ "SNI", "FACEBOOK", "graph.facebook.com" },
	{ "SNI", "WhatsappMedia", "media.fcgk35-1.fna.whatsapp.com" },
	{ "SNI", "TIKTOK", "api24-normal-alisg.tiktokv.com" },
	{ "SNI", "JOOX", "static.joox.com" },
	{ "Wildcard", "Ruangguru", "roboguru.ruangguru.com" },
	{ "Wildcard", "CatchplayWild", "partner.catchplay.com" },
	{ "Wildcard", "GOPAY", "app-stg.gopay.co.id" },
	{ "Wildcard", "GRAB", "grabacademyportal.grab.com" },
	{ "Wildcard", "NOICE", "test.noice.id" },
	{ "Wildcard", "UDEMY", "support.udemy.com" },
	{ "Wildcard", "ZOOM", "support.zoom.us" },
	{ "Wildcard", "VIU", "zaintest.vuclip.com" },
	{ "Wildcard", "LINE01", "ava.game.naver.com" },
	{ "Wildcard", "LINE02", "account.pmang.game.naver.com" },
	{ "Wildcard", "LINE03", "df.game.naver.com" },
	{ "Wildcard", "TIKTOKWild", "api24-normal.tiktokv.com" },
	{ "Wildcard", "NETFLIX", "openconnect.netflix.com" },
	{ "Wildcard", "VIDIO", "quiz.staging.vidio.com" },
	{ "Wildcard", "SPOTIFY", "investors.spotify.com" },
	{ "Wildcard", "RuangguruBayar", "bayar.ruangguru.com" },
}

local function trim(v)
	return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end
M.trim = trim

local function truthy(v)
	if v == true or v == 1 then return true end
	if type(v) == "string" then
		return v == "1" or v == "true" or v == "on" or v == "yes"
	end
	if type(v) == "table" then
		for _, x in ipairs(v) do
			if truthy(x) then return true end
		end
	end
	return false
end
M.truthy = truthy

function M.slugify(v)
	v = tostring(v or ""):lower()
	v = v:gsub("[^%w]+", "")
	if v == "" then v = "item" end
	return v
end

function M.is_ip(addr)
	return addr ~= nil and addr:match("^%d+%.%d+%.%d+%.%d+$") ~= nil
end

local function list_copy(t)
	local out = {}
	for _, v in ipairs(t or {}) do out[#out + 1] = v end
	return out
end
M.list_copy = list_copy

-- ---------------------------------------------------------------------------
-- data
-- ---------------------------------------------------------------------------

function M.defaults()
	return {
		general = {
			name_format = "{MODE} - {NAMA} - {PROTO}",
			port = "443",
			path_trojan = "/trojan-ws",
			path_vless = "/vless-ws",
			path_vmess = "/vmess-ws",
			cipher_vless = "auto",
			cipher_vmess = "auto",
			alter_id_vmess = "0",
			udp = true,
			tls = true,
			skip_cert_verify = true,
			tcp_concurrent = false,
			unified_delay = false,
			ip_version = "",
			store_selected = false,
			store_fake_ip = false,
			sniffer = false,
			dns_enable = false,
			fake_ip = false,
			fake_ip_range = "198.18.0.1/16",
			nameserver = { "8.8.8.8", "1.1.1.1", "https://dns.google/dns-query" },
			fallback = { "1.1.1.1", "8.8.4.4", "https://cloudflare-dns.com/dns-query" },
			fake_ip_filter = { "*.lan", "*.local" },
			proxy_server_nameserver = { "1.1.1.1", "8.8.8.8" },
			adblock = false,
			ad_domain = false,
			lan_direct = false,
			game_direct = false,
			game_direct_mode = "geosite",
			game_direct_sets = {},
		},
		flags = {
			group_bug = false,
			group_mode = false,
			load_balance = false,
			select = false,
			url_test = false,
			fallback = false,
			manual_select = false,
			bug_group_type = "load-balance",
		},
		accounts = {},
		bugs = {},
		groups = {},
		rules = {},
		state = {
			last_active = "",
			previous_active = "",
			last_file = "",
			bugs_version = 0,
			bugs_updated_at = "",
		},
	}
end

local function merge_defaults(dst, src)
	for k, v in pairs(src) do
		if dst[k] == nil then
			if type(v) == "table" then
				dst[k] = list_copy(v)
			else
				dst[k] = v
			end
		end
	end
end

function M.seed_account(d)
	if #d.accounts > 0 then return end
	local vals = {}
	if fs.access("/etc/config/akun") then
		local raw = fs.readfile("/etc/config/akun") or ""
		for k, v in raw:gmatch("option%s+([%w_]+)%s+'([^']*)'") do vals[k] = v end
	end
	d.accounts[1] = {
		slug = "utama",
		name = "UTAMA",
		server = vals.server or "",
		ws_tls_name = vals.ws_tls_name or vals.server or "",
		wildcard_suffix = vals.wildcard_suffix or "",
		credential = vals.credential or "",
		port = "443",
		note = "",
		expires = "",
		enabled = true,
	}
end

function M.seed_bugs(d)
	local have = {}
	local exists = {}
	for _, b in ipairs(d.bugs) do
		have[b.slug] = true
		exists[tostring(b.name) .. "|" .. tostring(b.address)] = true
	end
	for _, row in ipairs(SEED_CARDS) do
		local key = row[2] .. "|" .. row[3]
		if not exists[key] then
			local base = M.slugify(row[2])
			local slug = base
			if have[slug] then
				slug = base .. "_" .. row[1]:lower()
			end
			local n = 2
			while have[slug] do
				slug = base .. "_" .. row[1]:lower() .. n
				n = n + 1
			end
			d.bugs[#d.bugs + 1] = {
				slug = slug,
				name = row[2],
				address = row[3],
				methods = { row[1] },
				protocols = { "trojan", "vless", "vmess" },
				accounts = {},
				ov = {},
			}
			have[slug] = true
			exists[key] = true
		end
	end
end

local function valid_list(value, allowed, lower)
	local out, seen = {}, {}
	if type(value) == "string" then value = { value } end
	if type(value) ~= "table" then return out end
	for _, raw in ipairs(value) do
		local item = trim(raw)
		if lower then item = item:lower() end
		if allowed[item] and not seen[item] then
			seen[item] = true
			out[#out + 1] = item
		end
	end
	return out
end

local function same_set(a, b)
	if #a ~= #b then return false end
	local seen = {}
	for _, v in ipairs(a) do seen[v] = true end
	for _, v in ipairs(b) do
		if not seen[v] then return false end
	end
	return true
end

-- Merge katalog bug dari GitHub (bugs/cards.json) ke data lokal.
function M.merge_cards(d, payload)
	if type(payload) == "string" then
		local ok, parsed = pcall(jsonc.parse, payload)
		if not ok or type(parsed) ~= "table" then
			return nil, "Data bug remote tidak valid (JSON rusak)."
		end
		payload = parsed
	end
	if type(payload) ~= "table" or type(payload.cards) ~= "table" then
		return nil, "Data bug remote tidak memiliki daftar kartu."
	end
	local have_slug, by_slug, by_remote, by_key = {}, {}, {}, {}
	for _, b in ipairs(d.bugs) do
		if b.slug then
			have_slug[b.slug] = true
			by_slug[b.slug] = b
		end
		if b.remote_id and b.remote_id ~= "" then by_remote[b.remote_id] = b end
		by_key[tostring(b.name or "") .. "|" .. tostring(b.address or "")] = b
	end
	local allowed_m, allowed_p = {}, {}
	for _, m in ipairs(M.METHODS) do allowed_m[m] = true end
	for _, p in ipairs(M.PROTOS) do allowed_p[p] = true end
	local summary = { added = 0, updated = 0, unchanged = 0, skipped = 0 }
	for _, card in ipairs(payload.cards) do
		local okcard = type(card) == "table"
		local name, address, cid = "", "", ""
		if okcard then
			name = trim(card.name)
			address = trim(card.address)
			cid = trim(card.id)
			if cid == "" then cid = M.slugify(name) end
		end
		local methods = okcard and valid_list(card.methods, allowed_m, false) or {}
		local protos = okcard and valid_list(card.protocols, allowed_p, true) or {}
		local status = okcard and tostring(card.status or "active"):lower() or ""
		if not okcard or name == "" or address == "" or #methods == 0 or #protos == 0
			or (status ~= "" and status ~= "active") then
			summary.skipped = summary.skipped + 1
		else
			local key = name .. "|" .. address
			local bug = by_remote[cid] or by_key[key]
			if not bug then
				-- migrasi instalasi lama: slug sama + nama sama dianggap kartu yang sama
				local sb = by_slug[cid]
				if sb and sb.name == name then bug = sb end
			end
			if not bug then
				local base = M.slugify(name)
				local slug = base
				if have_slug[slug] then slug = base .. "_" .. M.slugify(cid) end
				local n = 2
				while have_slug[slug] do
					slug = base .. "_" .. M.slugify(cid) .. n
					n = n + 1
				end
				bug = {
					slug = slug,
					name = name,
					address = address,
					methods = methods,
					protocols = protos,
					accounts = {},
					ov = {},
					remote_id = cid,
					source = "remote",
				}
				d.bugs[#d.bugs + 1] = bug
				have_slug[slug] = true
				summary.added = summary.added + 1
			else
				local fields_changed = bug.name ~= name or bug.address ~= address
					or not same_set(bug.methods or {}, methods)
					or not same_set(bug.protocols or {}, protos)
				bug.name = name
				bug.address = address
				bug.methods = methods
				bug.protocols = protos
				bug.remote_id = cid
				if bug.source == nil or bug.source == "" then bug.source = "remote" end
				if fields_changed then
					summary.updated = summary.updated + 1
				else
					summary.unchanged = summary.unchanged + 1
				end
			end
			by_remote[cid] = bug
			by_key[key] = bug
		end
	end
	local ver = tonumber(payload.version)
	if ver then
		d.state.bugs_version = math.max(tonumber(d.state.bugs_version) or 0, ver)
	end
	d.state.bugs_updated_at = os.date("%Y-%m-%d %H:%M")
	summary.version = tonumber(d.state.bugs_version) or 0
	return summary
end

function M.write_accounts_conf(d)
	local out = {}
	for _, a in ipairs(d.accounts) do
		if a.enabled ~= false then
			out[#out + 1] = "[" .. tostring(a.slug) .. "]"
			out[#out + 1] = "name=" .. tostring(a.name or a.slug)
			out[#out + 1] = "server=" .. tostring(a.server or "")
			out[#out + 1] = "ws_tls_name=" .. tostring(a.ws_tls_name or "")
			out[#out + 1] = "suffix=" .. tostring(a.wildcard_suffix or "")
			out[#out + 1] = "credential=" .. tostring(a.credential or "")
			out[#out + 1] = "port=" .. tostring(a.port or "443")
		end
	end
	fs.writefile(M.ACCOUNTS, table.concat(out, "\n") .. "\n")
end

function M.load()
	local d
	local fresh = false
	if fs.access(M.DATA) then
		local raw = fs.readfile(M.DATA)
		if raw and #raw > 0 then
			local ok, parsed = pcall(jsonc.parse, raw)
			if ok and type(parsed) == "table" then d = parsed end
		end
	end
	local def = M.defaults()
	if not d then
		d = def
		fresh = true
	end
	d.general = d.general or {}
	merge_defaults(d.general, def.general)
	d.flags = d.flags or {}
	merge_defaults(d.flags, def.flags)
	d.accounts = d.accounts or {}
	d.bugs = d.bugs or {}
	d.groups = d.groups or {}
	d.rules = d.rules or {}
	d.state = d.state or {}
	merge_defaults(d.state, def.state)

	-- normalisasi tipe data dari JSON
	for _, a in ipairs(d.accounts) do
		if a.enabled == nil then a.enabled = true end
	end
	for _, b in ipairs(d.bugs) do
		b.methods = b.methods or {}
		b.protocols = b.protocols or {}
		b.accounts = b.accounts or {}
		b.ov = b.ov or {}
		if #b.methods == 0 then b.methods = { "WS" } end
		if #b.protocols == 0 then b.protocols = list_copy(M.PROTOS) end
	end

	-- migrasi nama grup lama -> nama deskriptif
	for _, r in ipairs(d.rules) do
		if r.target and M.RENAMES[r.target] then r.target = M.RENAMES[r.target] end
	end
	for _, grp in ipairs(d.groups) do
		if grp.name and M.RENAMES[grp.name] then grp.name = M.RENAMES[grp.name] end
		for i, m in ipairs(grp.members or {}) do
			if M.RENAMES[m] then grp.members[i] = M.RENAMES[m] end
		end
	end

	M.seed_account(d)
	-- Seed kartu bawaan hanya untuk data baru; setelah itu kartu dikelola lewat UI
	-- dan Update Bug supaya kartu yang dihapus user tidak muncul lagi.
	if fresh then M.seed_bugs(d) end
	M.write_accounts_conf(d)
	M.save(d)
	return d
end

function M.save(d)
	local ok = pcall(function()
		if not fs.stat(M.DIR) then fs.mkdirr(M.DIR) end
		fs.writefile(M.DATA, jsonc.stringify(d) .. "\n")
	end)
	return ok
end

-- ---------------------------------------------------------------------------
-- preset
-- ---------------------------------------------------------------------------

local function std_rules()
	return {
		{ type = "RULE-SET", payload = "adblock", target = "REJECT" },
		{ type = "DOMAIN-SUFFIX", payload = "adservice.google.com", target = "REJECT" },
		{ type = "DOMAIN-SUFFIX", payload = "local", target = "DIRECT" },
		{ type = "IP-CIDR", payload = "127.0.0.0/8", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR", payload = "10.0.0.0/8", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR", payload = "172.16.0.0/12", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR", payload = "192.168.0.0/16", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR", payload = "169.254.0.0/16", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR6", payload = "fc00::/7", target = "DIRECT", no_resolve = true },
		{ type = "IP-CIDR6", payload = "fe80::/10", target = "DIRECT", no_resolve = true },
		{ type = "MATCH", payload = "", target = "PILIH DI SINI" },
	}
end

function M.geosite_rows()
	return {
		{ type = "GEOSITE", payload = "category-games@cn", target = "DIRECT" },
		{ type = "GEOSITE", payload = "category-games", target = "DIRECT" },
	}
end

function M.keyword_rows()
	return {
		{ type = "DOMAIN-KEYWORD", payload = "moonton", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "mobilelegends", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "garena", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "freefire", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "pubgmobile", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "riotgames", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "valorant", target = "DIRECT" },
		{ type = "DOMAIN-KEYWORD", payload = "steamcommunity", target = "DIRECT" },
	}
end

function M.apply_preset(d, name)
	name = (name or ""):upper()
	local g, fl = d.general, d.flags

	g.adblock = false
	g.ad_domain = false
	g.lan_direct = false
	g.game_direct = false
	fl.group_bug = false
	fl.group_mode = false
	fl.load_balance = false
	fl.select = false
	fl.url_test = false
	fl.fallback = false
	fl.manual_select = false
	fl.bug_group_type = "load-balance"
	d.groups = {}
	d.rules = {}

	if name == "POLOSAN" then
		g.dns_enable = false
		g.fake_ip = false
		g.tcp_concurrent = false
		g.unified_delay = false
		g.store_selected = false
		g.store_fake_ip = false
		g.ip_version = ""
		g.sniffer = false
		return true
	end

	-- basis standar untuk preset lain
	g.dns_enable = true
	g.fake_ip = true
	g.tcp_concurrent = true
	g.unified_delay = true
	g.store_selected = true
	g.store_fake_ip = true
	g.ip_version = "ipv4-prefer"
	g.adblock = true
	g.ad_domain = true
	g.lan_direct = true
	fl.group_bug = true
	fl.group_mode = true
	fl.load_balance = true
	fl.select = true
	fl.url_test = true
	fl.manual_select = true
	d.rules = std_rules()

	if name == "STANDAR" then
		return true
	elseif name == "AUTOTEST" then
		fl.group_bug = false
		fl.group_mode = false
		fl.load_balance = false
		fl.select = false
		return true
	elseif name == "FALLBACKBUG" then
		fl.bug_group_type = "fallback"
		fl.load_balance = false
		fl.select = false
		fl.url_test = false
		return true
	elseif name == "MULTIMETODE" then
		for _, b in ipairs(d.bugs) do
			b.methods = list_copy(M.METHODS)
		end
		return true
	elseif name == "GAMEDIRECT" then
		g.game_direct = true
		g.game_direct_mode = "geosite"
		g.game_direct_sets = M.geosite_rows()
		return true
	elseif name == "FALLBACK2" or name == "LB2" then
		if #d.accounts < 2 then
			return false, "Preset ini butuh minimal 2 akun."
		end
		fl.group_bug = false
		fl.group_mode = false
		fl.load_balance = false
		fl.select = false
		fl.url_test = false
		fl.fallback = false
		fl.manual_select = false
		local names = {}
		for i = 1, 2 do
			local a = d.accounts[i]
			local label = (a.name or a.slug):upper()
			local grp
			if name == "FALLBACK2" then
				grp = { name = "AUTO - Bagi Rata - " .. label, type = "load-balance", strategy = "round-robin",
					url = "http://www.gstatic.com/generate_204", interval = "300", timeout = "5000",
					members = { "@AKUN:" .. a.slug } }
			else
				grp = { name = "AKUN - " .. label, type = "select", members = { "@AKUN:" .. a.slug } }
			end
			d.groups[#d.groups + 1] = grp
			names[#names + 1] = grp.name
		end
		if name == "FALLBACK2" then
			d.groups[#d.groups + 1] = { name = "AUTO - Cadangan", type = "fallback",
				url = "http://www.gstatic.com/generate_204", interval = "300", timeout = "5000", members = names }
		else
			d.groups[#d.groups + 1] = { name = "AUTO - Bagi Rata", type = "load-balance", strategy = "round-robin",
				url = "http://www.gstatic.com/generate_204", interval = "300", timeout = "5000", members = names }
		end
		d.groups[#d.groups + 1] = { name = "PILIH DI SINI", type = "select",
			members = { d.groups[#d.groups].name } }
		return true
	end

	return false, "Preset tidak dikenal."
end

-- ---------------------------------------------------------------------------
-- generation
-- ---------------------------------------------------------------------------

local function endpoint(d, acc, bug, method)
	local ov = bug.ov or {}
	local server, tls, host
	if method == "WS" then
		server = bug.address
		tls = acc.ws_tls_name or acc.server
		host = tls
	elseif method == "SNI" then
		server = acc.server
		tls = bug.address
		host = acc.server
	else
		server = bug.address
		tls = tostring(bug.address) .. tostring(acc.wildcard_suffix or "")
		host = tls
	end
	if ov.server and ov.server ~= "" then server = ov.server end
	if ov.sni and ov.sni ~= "" then tls = ov.sni end
	if ov.host and ov.host ~= "" then host = ov.host end
	return server, tls, host
end

local function make_proxy(d, acc, bug, method, proto, multi_acc)
	local g = d.general
	local ov = bug.ov or {}
	local server, tls, host = endpoint(d, acc, bug, method)
	local port = trim(ov.port)
	if port == "" then port = trim(acc.port) end
	if port == "" then port = trim(g.port) end
	if port == "" then port = "443" end

	local path = trim(ov.path)
	if path == "" then path = trim(g["path_" .. proto]) end

	local udp = g.udp
	if ov.udp == "1" then udp = true elseif ov.udp == "0" then udp = false end
	local tls_on = g.tls
	if ov.tls == "1" then tls_on = true elseif ov.tls == "0" then tls_on = false end
	local scv = g.skip_cert_verify
	if ov.skip_cert_verify == "1" then scv = true elseif ov.skip_cert_verify == "0" then scv = false end

	local cipher = trim(ov.cipher)
	if cipher == "" then cipher = trim(g["cipher_" .. proto]) end
	local alter = trim(ov.alter_id)
	if alter == "" then alter = trim(g.alter_id_vmess) end
	if alter == "" then alter = "0" end

	local fmt = g.name_format or "{MODE} - {NAMA} - {PROTO}"
	if multi_acc and not fmt:find("{AKUN}") then
		fmt = "{AKUN} - " .. fmt
	end
	local name = fmt
		:gsub("{AKUN}", acc.name or acc.slug)
		:gsub("{MODE}", method)
		:gsub("{NAMA}", bug.name or bug.slug)
		:gsub("{PROTO}", M.PROTO_TAG[proto] or proto)

	return {
		name = name,
		type = proto,
		server = server,
		port = port,
		credential = acc.credential or "",
		tls_name = tls,
		host = host,
		path = path,
		udp = udp,
		tls_on = tls_on,
		scv = scv,
		cipher = cipher,
		alter = alter,
		method = method,
		account = acc.slug,
		bug = bug.slug,
	}
end

local function proxy_yaml(p)
	local L = {}
	local function add(s) L[#L + 1] = s end
	add("- name: " .. p.name)
	add("  type: " .. p.type)
	add("  server: " .. tostring(p.server))
	add("  port: " .. tostring(p.port))
	if p.type == "trojan" then
		add("  password: " .. tostring(p.credential))
		add("  sni: " .. tostring(p.tls_name))
	else
		add("  uuid: " .. tostring(p.credential))
		if p.type == "vmess" then add("  alterId: " .. tostring(p.alter)) end
		if p.cipher ~= "" then add("  cipher: " .. tostring(p.cipher)) end
		add("  servername: " .. tostring(p.tls_name))
	end
	if p.scv then add("  skip-cert-verify: true") end
	if p.udp then add("  udp: true") end
	if p.tls_on then add("  tls: true") end
	add("  network: ws")
	add("  ws-opts:")
	add('    path: "' .. tostring(p.path) .. '"')
	add("    headers:")
	add("      Host: " .. tostring(p.host))
	add("  x-akun: " .. tostring(p.account))
	add("  x-mode: " .. tostring(p.method))
	return table.concat(L, "\n")
end

local function expand_members(members, ctx)
	local out = {}
	for _, m in ipairs(members or {}) do
		m = trim(m)
		if m == "@PROXIES" then
			for _, n in ipairs(ctx.all_names) do out[#out + 1] = n end
		elseif m == "@BUG" then
			for _, n in ipairs(ctx.bug_group_names) do out[#out + 1] = n end
		elseif m:match("^@BUG:") then
			local method = m:sub(6)
			for _, n in ipairs(ctx.bug_group_names) do
				if ctx.bug_group_methods[n] and ctx.bug_group_methods[n][method] then
					out[#out + 1] = n
				end
			end
		elseif m:match("^@AKUN:") then
			local slug = m:sub(7)
			for _, n in ipairs(ctx.account_proxies[slug] or {}) do out[#out + 1] = n end
		elseif m ~= "" then
			out[#out + 1] = m
		end
	end
	return out
end

local function group_yaml(grp, resolved)
	local L = {}
	local function add(s) L[#L + 1] = s end
	add("- name: " .. grp.name)
	add("  type: " .. grp.type)
	if grp.type == "load-balance" and grp.strategy and grp.strategy ~= "" then
		add("  strategy: " .. grp.strategy)
	end
	if grp.url and grp.url ~= "" then add("  url: " .. grp.url) end
	if grp.interval and grp.interval ~= "" then add("  interval: " .. tostring(grp.interval)) end
	if grp.timeout and grp.timeout ~= "" then add("  timeout: " .. tostring(grp.timeout)) end
	if grp.type == "url-test" and grp.tolerance and grp.tolerance ~= "" then
		add("  tolerance: " .. tostring(grp.tolerance))
	end
	if grp.lazy then add("  lazy: true") end
	add("  proxies:")
	for _, m in ipairs(resolved) do add("    - " .. m) end
	return table.concat(L, "\n")
end

local function rule_yaml(r)
	if (r.type or ""):upper() == "MATCH" then
		return "- MATCH," .. r.target
	end
	local line = "- " .. r.type .. "," .. (r.payload or "") .. "," .. r.target
	if r.no_resolve then line = line .. ",no-resolve" end
	return line
end

local function has_group(groups, name)
	for _, g in ipairs(groups) do
		if g.name == name then return true end
	end
	return false
end

function M.build(d, sel)
	local g = d.general
	local fl = d.flags
	local errors = {}

	local accs = {}
	for _, a in ipairs(d.accounts) do
		if a.enabled ~= false and sel.accounts[a.slug] then
			accs[#accs + 1] = a
		end
	end
	if #accs == 0 then errors[#errors + 1] = "Tidak ada akun terpilih." end

	local proxies = {}
	local by_bug = {}
	local by_bug_method = {}
	local by_account = {}
	local by_method = { WS = {}, SNI = {}, Wildcard = {} }
	local all_names = {}
	local bug_order = {}
	local seen = {}

	for _, bug in ipairs(d.bugs) do
		if sel.bugs[bug.slug] then
			if M.is_ip(bug.address) and sel.methods["Wildcard"] and (function()
				for _, m in ipairs(bug.methods) do if m == "Wildcard" then return true end end
				return false
			end)() then
				errors[#errors + 1] = "Bug " .. bug.name .. ": alamat IP tidak bisa dipakai metode Wildcard."
			end

			local picked = {}
			for _, a in ipairs(accs) do
				local allowed = (#bug.accounts == 0)
				if not allowed then
					for _, s in ipairs(bug.accounts) do
						if s == a.slug then allowed = true end
					end
				end
				if allowed then picked[#picked + 1] = a end
			end

			if #picked > 0 then bug_order[#bug_order + 1] = bug end

			for _, a in ipairs(picked) do
				for _, method in ipairs(bug.methods) do
					if sel.methods[method] then
						for _, proto in ipairs(bug.protocols) do
							if sel.protocols[proto] then
								local p = make_proxy(d, a, bug, method, proto, #picked > 1)
								if seen[p.name] then
									errors[#errors + 1] = "Nama proxy duplikat: " .. p.name
								end
								seen[p.name] = true
								proxies[#proxies + 1] = p
								all_names[#all_names + 1] = p.name
								by_bug[bug.slug] = by_bug[bug.slug] or {}
								table.insert(by_bug[bug.slug], p.name)
								by_bug_method[bug.slug] = by_bug_method[bug.slug] or {}
								by_bug_method[bug.slug][method] = by_bug_method[bug.slug][method] or {}
								table.insert(by_bug_method[bug.slug][method], p.name)
								by_account[a.slug] = by_account[a.slug] or {}
								table.insert(by_account[a.slug], p.name)
								table.insert(by_method[method], p.name)
							end
						end
					end
				end
			end
		end
	end

	if #proxies == 0 then errors[#errors + 1] = "Tidak ada proxy yang dihasilkan. Periksa pilihan akun/bug/metode/protokol." end

	-- grup otomatis dari ceklis
	local groups = {}
	local bug_group_names = {}
	local bug_group_methods = {}

	if fl.group_bug then
		for _, bug in ipairs(bug_order) do
			local names = by_bug[bug.slug] or {}
			if #names > 0 then
				local name = "BUG - " .. (bug.name or bug.slug or "")
				local grp = {
					name = name,
					type = fl.bug_group_type or "load-balance",
					strategy = "round-robin",
					url = "http://www.gstatic.com/generate_204",
					interval = "300",
					timeout = "5000",
					tolerance = "50",
					members = names,
				}
				groups[#groups + 1] = grp
				bug_group_names[#bug_group_names + 1] = name
				bug_group_methods[name] = {}
				for m, _ in pairs(by_bug_method[bug.slug] or {}) do
					bug_group_methods[name][m] = true
				end
			end
		end
	end

	local ctx = {
		all_names = all_names,
		bug_group_names = bug_group_names,
		bug_group_methods = bug_group_methods,
		account_proxies = by_account,
	}

	if fl.group_mode then
		for _, method in ipairs(M.METHODS) do
			if #by_method[method] > 0 then
				groups[#groups + 1] = {
					name = "MODE - " .. method,
					type = "select",
					members = fl.group_bug and { "@BUG:" .. method } or by_method[method],
				}
			end
		end
	end

	local base = fl.group_bug and { "@BUG" } or all_names
	if fl.load_balance then
		groups[#groups + 1] = { name = "AUTO - Bagi Rata", type = "load-balance", strategy = "round-robin",
			url = "http://www.gstatic.com/generate_204", interval = "300", timeout = "5000", members = base }
	end
	if fl.select then
		groups[#groups + 1] = { name = "SEMUA - Pilih Manual", type = "select", members = base }
	end
	if fl.url_test then
		groups[#groups + 1] = { name = "AUTO - Tercepat", type = "url-test", url = "http://cp.cloudflare.com/generate_204",
			interval = "300", timeout = "5000", tolerance = "50", members = base }
	end
	if fl.fallback then
		groups[#groups + 1] = { name = "AUTO - Cadangan", type = "fallback", url = "http://www.gstatic.com/generate_204",
			interval = "300", timeout = "5000", members = base }
	end
	if fl.manual_select then
		local by_name = {}
		for _, grp in ipairs(groups) do by_name[grp.name] = grp end
		-- Grup global & per-metode dulu (default = URLTEST), grup BUG-* belakangan.
		local members = {}
		for _, n in ipairs({ "AUTO - Tercepat", "AUTO - Cadangan", "AUTO - Bagi Rata", "SEMUA - Pilih Manual" }) do
			if by_name[n] then members[#members + 1] = n end
		end
		for _, m in ipairs(M.METHODS) do
			local n = "MODE - " .. m
			if by_name[n] then members[#members + 1] = n end
		end
		for _, grp in ipairs(groups) do
			if not grp.name:match("^AUTO %-") and not grp.name:match("^SEMUA %-")
				and not grp.name:match("^MODE %-") then
				members[#members + 1] = grp.name
			end
		end
		if #members == 0 then members = all_names end
		groups[#groups + 1] = { name = "PILIH DI SINI", type = "select", members = members }
	end

	-- grup kustom dari editor
	for _, row in ipairs(d.groups or {}) do
		if row.name and row.name ~= "" then
			local replaced = false
			for i, grp in ipairs(groups) do
				if grp.name == row.name then
					groups[i] = row
					replaced = true
				end
			end
			if not replaced then groups[#groups + 1] = row end
		end
	end

	-- resolve anggota + validasi grup
	local known_proxies = {}
	for _, n in ipairs(all_names) do known_proxies[n] = true end
	local known_groups = {}
	for _, grp in ipairs(groups) do
		if known_groups[grp.name] then errors[#errors + 1] = "Nama grup duplikat: " .. grp.name end
		known_groups[grp.name] = true
	end

	local resolved = {}
	for _, grp in ipairs(groups) do
		local members = expand_members(grp.members, ctx)
		if #members == 0 then
			errors[#errors + 1] = "Grup " .. grp.name .. " tidak punya anggota."
		end
		for _, m in ipairs(members) do
			if not known_proxies[m] and not known_groups[m] then
				errors[#errors + 1] = "Grup " .. grp.name .. " merujuk nama tidak dikenal: " .. m
			end
		end
		resolved[grp.name] = members
	end

	-- deteksi siklus
	local visiting, visited = {}, {}
	local function visit(name)
		if visited[name] then return false end
		if visiting[name] then return true end
		visiting[name] = true
		for _, m in ipairs(resolved[name] or {}) do
			if known_groups[m] and visit(m) then return true end
		end
		visiting[name] = nil
		visited[name] = true
		return false
	end
	for _, grp in ipairs(groups) do
		if visit(grp.name) then
			errors[#errors + 1] = "Siklus grup terdeteksi pada " .. grp.name
			break
		end
	end

	-- aturan
	local rules = {}
	for _, r in ipairs(d.rules or {}) do
		if trim(r.type) ~= "" then
			rules[#rules + 1] = {
				type = trim(r.type),
				payload = r.payload or "",
				target = trim(r.target),
				no_resolve = truthy(r.no_resolve),
			}
		end
	end

	if g.game_direct then
		local rows = g.game_direct_sets
		if not rows or #rows == 0 then
			rows = (g.game_direct_mode == "keyword") and M.keyword_rows() or M.geosite_rows()
		end
		local insert_at = #rules + 1
		for i, r in ipairs(rules) do
			if (r.type or ""):upper() == "MATCH" then insert_at = i break end
		end
		for _, r in ipairs(rows) do
			table.insert(rules, insert_at, { type = trim(r.type), payload = r.payload or "", target = trim(r.target) })
			insert_at = insert_at + 1
		end
	end

	-- MATCH otomatis
	local match_idx
	for i, r in ipairs(rules) do
		if (r.type or ""):upper() == "MATCH" then match_idx = i end
	end
	if #rules > 0 and not match_idx then
		local target = "DIRECT"
		for _, cand in ipairs({ "PILIH DI SINI", "SEMUA - Pilih Manual", "AUTO - Bagi Rata", "AUTO - Tercepat", "AUTO - Cadangan" }) do
			if known_groups[cand] then target = cand break end
		end
		rules[#rules + 1] = { type = "MATCH", payload = "", target = target }
		match_idx = #rules
	end

	-- grup otomatis saat rules aktif tapi tidak ada grup
	if #rules > 0 and next(known_groups) == nil and #all_names > 0 then
		groups[#groups + 1] = { name = "SELECT", type = "select", members = all_names }
		resolved["SELECT"] = all_names
		known_groups["SELECT"] = true
		if not match_idx then
			rules[#rules + 1] = { type = "MATCH", payload = "", target = "SELECT" }
		else
			rules[match_idx].target = "SELECT"
		end
	end

	for _, r in ipairs(rules) do
		local t = (r.type or ""):upper()
		if t == "MATCH" then
			if r.target == "" then
				errors[#errors + 1] = "MATCH tidak punya target."
			end
		elseif r.target == "" then
			errors[#errors + 1] = "Rule " .. r.type .. " tidak punya target."
		end
		if r.target ~= "" and not known_groups[r.target]
			and r.target ~= "DIRECT" and r.target ~= "REJECT" and r.target ~= "REJECT-DROP" and r.target ~= "PASS" then
			errors[#errors + 1] = "Rule " .. r.type .. " merujuk target tidak dikenal: " .. r.target
		end
	end

	if #errors > 0 then
		return nil, errors, { proxies = proxies, groups = groups }
	end

	-- YAML
	local out = {}
	local function add(s) out[#out + 1] = s end

	if g.dns_enable then
		add("dns:")
		add("  enable: true")
		add("  ipv6: false")
		if g.fake_ip then
			add("  enhanced-mode: fake-ip")
			if g.fake_ip_range and g.fake_ip_range ~= "" then
				add("  fake-ip-range: " .. g.fake_ip_range)
			end
			if #g.fake_ip_filter > 0 then
				add("  fake-ip-filter:")
				for _, v in ipairs(g.fake_ip_filter) do add('    - "' .. v .. '"') end
			end
		else
			add("  enhanced-mode: redir-host")
		end
		if #g.proxy_server_nameserver > 0 then
			add("  proxy-server-nameserver:")
			for _, v in ipairs(g.proxy_server_nameserver) do add("    - " .. v) end
		end
		if #g.nameserver > 0 then
			add("  nameserver:")
			for _, v in ipairs(g.nameserver) do add("    - " .. v) end
		end
		if #g.fallback > 0 then
			add("  fallback:")
			for _, v in ipairs(g.fallback) do add("    - " .. v) end
		end
		add("")
	end

	local has_extra = g.dns_enable or #rules > 0 or #groups > 0
		or g.tcp_concurrent or g.unified_delay or g.store_selected or g.store_fake_ip
		or (g.ip_version and g.ip_version ~= "") or g.sniffer
	if has_extra then
		if #rules > 0 then
			add("mode: rule")
		end
		add("log-level: info")
		if g.ip_version and g.ip_version ~= "" then add("ip-version: " .. g.ip_version) end
		if g.tcp_concurrent then add("tcp-concurrent: true") end
		if g.unified_delay then add("unified-delay: true") end
		if g.store_selected or g.store_fake_ip then
			add("profile:")
			if g.store_selected then add("  store-selected: true") end
			if g.store_fake_ip then add("  store-fake-ip: true") end
		end
		if g.sniffer then
			add("sniffer:")
			add("  enable: true")
			add("  sniff:")
			add("    TLS:")
			add("      ports: [443]")
			add("    HTTP:")
			add("      ports: [80]")
		end
	end

	add("proxies:")
	for _, p in ipairs(proxies) do add(proxy_yaml(p)) end

	if #groups > 0 then
		add("")
		add("proxy-groups:")
		for _, grp in ipairs(groups) do add(group_yaml(grp, resolved[grp.name] or {})) end
	end

	if g.adblock then
		add("")
		add("rule-providers:")
		add("  adblock:")
		add("    type: http")
		add("    behavior: domain")
		add("    format: text")
		add("    url: https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/reject.txt")
		add("    path: ./ruleset/reject.txt")
		add("    interval: 86400")
	end

	if #rules > 0 then
		add("")
		add("rules:")
		for _, r in ipairs(rules) do add(rule_yaml(r)) end
	end

	local watermark = "# Config Generator (for educational purposes only) - https://github.com/imcholis/config-generator-openwrt"
	return watermark .. "\n" .. table.concat(out, "\n") .. "\n", nil, {
		proxies = proxies,
		groups = groups,
		resolved = resolved,
		rules = rules,
	}
end

return M
