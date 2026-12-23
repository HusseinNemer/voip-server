# Lab 7 - Step 5: the 7 edits (5a-5g) to /etc/kamailio/kamailio.cfg
#
# How it works:
#   Each edit is "find this exact text  ->  put this text instead".
#   The script checks that every "find" text is in the file exactly ONE time.
#   If any check fails, it stops and changes NOTHING.
#   It refuses to run if the backup kamailio.cfg.orig does not exist.
#
# Run on the VM:  sudo python3 setup-kamailio.py

import os
import sys

CFG = "/etc/kamailio/kamailio.cfg"
BACKUP = CFG + ".orig"
IP = "192.168.1.10"

if not os.path.exists(BACKUP):
    sys.exit("STOP: no backup. First run: sudo cp -a " + CFG + " " + BACKUP)

text = open(CFG).read()

EDITS = [
    # 5a - turn on the features (switches directly under #!KAMAILIO)
    ("5a features",
     "#!KAMAILIO\n",
     "#!KAMAILIO\n"
     "#!define WITH_MYSQL\n"
     "#!define WITH_AUTH\n"
     "#!define WITH_USRLOCDB\n"
     "#!define WITH_NAT\n"
     "#!define WITH_RTPENGINE\n"
     "#!define WITH_TLS\n"),

    # 5b - ports and domain (below the example listen line)
    ("5b listen + alias",
     "# listen=udp:10.0.0.10:5060\n",
     "# listen=udp:10.0.0.10:5060\n"
     "listen=udp:" + IP + ":5060\n"
     "listen=tcp:" + IP + ":5060\n"
     "listen=tcp:" + IP + ":5066\n"
     "listen=tls:" + IP + ":7443\n"
     'alias="' + IP + '"\n'
     "tcp_accept_no_cl=yes\n"),

    # 5c (part 1) - load the WebSocket modules (below the JSONRPC xhttp block)
    ("5c loadmodule",
     '#!ifdef WITH_JSONRPC\nloadmodule "xhttp.so"\n#!endif\n',
     '#!ifdef WITH_JSONRPC\nloadmodule "xhttp.so"\n#!endif\n'
     'loadmodule "xhttp.so"\n'
     'loadmodule "websocket.so"\n'),

    # 5c (part 2) + 5d - tls path is already right; add websocket keepalive after it
    ("5c/5d modparam",
     '# ----- tls params -----\nmodparam("tls", "config", "/etc/kamailio/tls.cfg")\n#!endif\n',
     '# ----- tls params -----\nmodparam("tls", "config", "/etc/kamailio/tls.cfg")\n#!endif\n'
     "\n"
     "# ----- websocket params -----\n"
     'modparam("websocket", "keepalive_mechanism", 1)\n'),

    # 5e - browsers count as NAT'ed (19 + 64 = 83, 64 = came over WebSocket)
    ("5e NATDETECT",
     'nat_uac_test("19")',
     'nat_uac_test("83")'),

    # 5f - WebRTC media flags: the if/else with two rtpengine_manage lines -> one line
    ("5f NATMANAGE",
     '\tif(nat_uac_test("8")) {\n'
     '\t\trtpengine_manage("SIP-source-address replace-origin replace-session-connection");\n'
     '\t} else {\n'
     '\t\trtpengine_manage("replace-origin replace-session-connection");\n'
     '\t}\n',
     '\trtpengine_manage("replace-origin replace-session-connection ICE=force SDES-off '
     'transport-protocol=UDP/TLS/RTP/SAVPF rtcp-mux-require");\n'),
]

# 5g - WebSocket handshake handler, added at the end of the file
EVENT_ROUTE = r'''
# Lab 7 - WebSocket handshake (browser asks to upgrade HTTP -> WebSocket)
event_route[xhttp:request] {
	set_reply_close();
	set_reply_no_connect();
	if ($Rp != 5066 && $Rp != 7443) {
		xhttp_reply("403", "Forbidden", "", "");
		exit;
	}
	if ($hdr(Upgrade) =~ "websocket" && $hdr(Connection) =~ "Upgrade" && $rm =~ "GET") {
		if (ws_handle_handshake()) {
			exit;
		}
	}
	xhttp_reply("404", "Not Found", "", "");
}
'''

# Check first: every "find" text must be there exactly once
ok = True
for name, old, new in EDITS:
    n = text.count(old)
    print("check %-16s found %d time(s)" % (name, n))
    if n != 1:
        ok = False
if "ws_handle_handshake" in text:
    print("check 5g            already in the file")
    ok = False

if not ok:
    sys.exit("STOP: a check failed. Nothing was changed.")

# All checks passed: make the edits and save
for name, old, new in EDITS:
    text = text.replace(old, new)
text = text.rstrip("\n") + "\n" + EVENT_ROUTE

open(CFG, "w").write(text)
print("DONE: 7 edits written to " + CFG)
