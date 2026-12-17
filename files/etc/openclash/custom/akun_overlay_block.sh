# >>> config-generator
# Akun VPS overlay (multi-akun) - Config Generator
# https://github.com/imcholis/config-generator-openwrt
AKUN_CONF="/etc/openclash/generator/accounts.conf"
CONFIG_FILE="${1:-$CONFIG_FILE}"
LOG_FILE="${LOG_FILE:-/tmp/openclash.log}"
LOGTIME="${LOGTIME:-$(date '+%Y-%m-%d %H:%M:%S')}"
if [ -f "$AKUN_CONF" ] && [ -n "$CONFIG_FILE" ]; then
   /usr/bin/ruby -ryaml -rYAML -I "/usr/share/openclash" -E UTF-8 -e "
      begin
         Value = YAML.load_file('$CONFIG_FILE');
         accounts = {};
         current = nil;
         File.foreach('$AKUN_CONF') do |line|
            line = line.strip;
            if line.start_with?('[') && line.end_with?(']')
               current = line[1..-2]; accounts[current] = {};
            elsif current && (idx = line.index('='))
               accounts[current][line[0...idx]] = line[(idx + 1)..-1];
            end
         end
         (Value['proxies'] || []).each do |p|
            acc = p['x-akun'] ? accounts[p['x-akun'].to_s] : nil;
            mode = p['x-mode'] ? p['x-mode'].to_s : nil;
            unless acc
               mode = p['name'].to_s.split(' - ')[0];
               acc = accounts.values.first;
            end
            if acc && acc['server'] && acc['server'] != ''
               server = acc['server']; ws_tls = acc['ws_tls_name'].to_s;
               suffix = acc['suffix'].to_s; cred = acc['credential'].to_s;
               tls_key = (p['type'] == 'trojan') ? 'sni' : 'servername';
               ws = p['ws-opts'];
               if mode == 'WS'
                  p[tls_key] = ws_tls;
                  ws['headers']['Host'] = ws_tls if ws && ws['headers'];
               elsif mode == 'SNI'
                  p['server'] = server;
                  ws['headers']['Host'] = server if ws && ws['headers'];
               elsif mode == 'Wildcard'
                  wc = p['server'].to_s + suffix;
                  p[tls_key] = wc;
                  ws['headers']['Host'] = wc if ws && ws['headers'];
               end
               if p['type'] == 'trojan'
                  p['password'] = cred;
               else
                  p['uuid'] = cred;
               end
            end
         end;
         File.open('$CONFIG_FILE','w') {|f| YAML.dump(Value, f)};
         puts '${LOGTIME} Akun VPS: overwrite applied (accounts.conf)';
      rescue Exception => e
         puts '${LOGTIME} Error: Apply Akun VPS Failed, [' + e.message + ']';
      end" 2>/dev/null >> $LOG_FILE
fi
# <<< config-generator
