#!/bin/zsh
# run.sh BUILD_DIR HOME OUT.json : one GIZMATE_PERF run of BUILD_DIR's release binary in HOME, in the desktop session.
# The binary, not an .app: its settings then live under "Gizmate", away from an installed copy's, and Sparkle stays quiet.
set -e
B=${1:A} H=${2:A} O=${3:A} L=com.gizmate.perf
pgrep -x Gizmate && { echo "Gizmate is already running here" >&2; exit 1; }
rm -f $O; mkdir -p ${O:h}
cat > /tmp/$L.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Label</key><string>$L</string>
<key>ProgramArguments</key><array><string>$B/.build/release/Gizmate</string></array><key>RunAtLoad</key><true/><key>ProcessType</key><string>Interactive</string>
<key>EnvironmentVariables</key><dict><key>GIZMATE_PERF</key><string>$O</string><key>HOME</key><string>$H</string><key>CFFIXED_USER_HOME</key><string>$H</string><key>GIZMATE_PERF_ONLY</key><string>${ONLY:-ring,edges,press,window,idle}</string>${PAGES:+<key>GIZMATE_PERF_PAGES</key><string>$PAGES</string>}<key>SHELL</key><string>/bin/zsh</string></dict>
<key>StandardErrorPath</key><string>$O.log</string><key>StandardOutPath</key><string>$O.log</string></dict></plist>
P
launchctl bootout gui/$UID/$L 2>/dev/null || true
launchctl bootstrap gui/$UID /tmp/$L.plist
for i in {1..400}; do [ -f $O ] && break; sleep 1; done
sleep 1; launchctl bootout gui/$UID/$L 2>/dev/null || true
[ -f $O ] || { echo "no numbers; see $O.log" >&2; exit 1; }
