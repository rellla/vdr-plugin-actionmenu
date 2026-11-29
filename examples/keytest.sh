#!/bin/sh
# keytest.sh - show the keys of VDR, which are assigned to the keys of the
# remote control or the keyboard, in the action menu (see the "Key test"
# submenu of actionmenu.conf.example)
#
# The keys are read from LIRC (irw) and from the keyboards (/dev/input), so
# these entries of remote.conf are found:
#
#   LIRC.*     the key names of lircd
#   KBD.*      VDR's keyboard on the Linux console (see KeyCodes())
#   USBKBD.*   the usbkbd plugin (keysym names of xkb)
#
# The input devices, which other programs grab exclusively (e.g. the remote
# plugin with -i), can't be read.
#
# Only the remotes are shown, which VDR uses (see REMOTES).
#
# The last keys are written to /tmp/keytest.txt (the newest one first, "-"
# for none yet), VDR ignores the remote control meanwhile. Back twice or no
# key for IDLE seconds ends the test, then a Back closes the menu.
#
# Usage: keytest.sh [<remote.conf> [<input device> ...]]
#        (default: the keyboards of /proc/bus/input/devices and
#        /dev/usbkbd_event)

CONF=${1:-/var/lib/vdr/remote.conf}
[ $# -gt 0 ] && shift
LAYOUT=de
# the remotes of remote.conf to show, e.g. "USBKBD" (empty: the ones VDR uses)
REMOTES=""
IDLE=30
NLINES=5
OUT=/tmp/keytest.txt
FIFO=/tmp/keytest.$$
STAMP=/tmp/keytest.$$.time

svdrp() { svdrpsend "$@" >/dev/null 2>&1; }

# The codes of a keyboard key
#
# $1: key code of the input device (linux/input-event-codes.h)
# $2: 1, if Shift is pressed
# $3: 1, if NumLock is on
# sets: name (e.g. "Up"), kbd (the hex code of the Linux console without the
#       leading zeros, e.g. "1B5B41") and xkb (the keysym name, e.g. "Up")
KeyCodes() {
	name="" kbd="" xkb="" char=""
	de=""
	[ "$LAYOUT" = de ] && de=1

	case $1 in
	1)	name=Esc kbd=1B xkb=Escape ;;
	14)	name=Backspace kbd=7F xkb=BackSpace ;;
	15)	name=Tab kbd=09 xkb=Tab ;;
	28)	name=Enter kbd=0D xkb=Return ;;
	96)	name=KP_Enter kbd=0D xkb=KP_Enter ;;
	57)	name=Space kbd=20 xkb=space ;;
	[2-9])	char=$(($1 - 1)) ;;
	10)	char=9 ;;
	11)	char=0 ;;
	12)	if [ "$de" ]; then name=ß kbd=DF xkb=ssharp; else char=- xkb=minus; fi ;;
	13)	if [ "$de" ]; then name=´ xkb=dead_acute; else char== xkb=equal; fi ;;
	26)	if [ "$de" ]; then name=ü kbd=FC xkb=udiaeresis; else char=[ xkb=bracketleft; fi ;;
	27)	if [ "$de" ]; then char=+ xkb=plus; else char=] xkb=bracketright; fi ;;
	39)	if [ "$de" ]; then name=ö kbd=F6 xkb=odiaeresis; else char=';' xkb=semicolon; fi ;;
	40)	if [ "$de" ]; then name=ä kbd=E4 xkb=adiaeresis; else char="'" xkb=apostrophe; fi ;;
	41)	if [ "$de" ]; then name=^ xkb=dead_circumflex; else char='`' xkb=grave; fi ;;
	43)	if [ "$de" ]; then char='#' xkb=numbersign; else char='\' xkb=backslash; fi ;;
	51)	char=, xkb=comma ;;
	52)	char=. xkb=period ;;
	53)	if [ "$de" ]; then char=- xkb=minus; else char=/ xkb=slash; fi ;;
	86)	char='<' xkb=less ;;
	55)	char='*' xkb=KP_Multiply ;;
	74)	char=- xkb=KP_Subtract ;;
	78)	char=+ xkb=KP_Add ;;
	98)	char=/ xkb=KP_Divide ;;
	59)	name=F1 kbd=1B5B5B41 ;;
	60)	name=F2 kbd=1B5B5B42 ;;
	61)	name=F3 kbd=1B5B5B43 ;;
	62)	name=F4 kbd=1B5B5B44 ;;
	63)	name=F5 kbd=1B5B5B45 ;;
	64)	name=F6 kbd=1B5B31377E ;;
	65)	name=F7 kbd=1B5B31387E ;;
	66)	name=F8 kbd=1B5B31397E ;;
	67)	name=F9 kbd=1B5B32307E ;;
	68)	name=F10 kbd=1B5B32317E ;;
	87)	name=F11 kbd=1B5B32337E ;;
	88)	name=F12 kbd=1B5B32347E ;;
	102)	name=Home kbd=1B5B317E ;;
	103)	name=Up kbd=1B5B41 ;;
	104)	name=PageUp kbd=1B5B357E xkb=Prior ;;
	105)	name=Left kbd=1B5B44 ;;
	106)	name=Right kbd=1B5B43 ;;
	107)	name=End kbd=1B5B347E ;;
	108)	name=Down kbd=1B5B42 ;;
	109)	name=PageDown kbd=1B5B367E xkb=Next ;;
	110)	name=Insert kbd=1B5B327E ;;
	111)	name=Delete kbd=1B5B337E ;;
	113)	name=Mute xkb=XF86AudioMute ;;
	114)	name=VolumeDown xkb=XF86AudioLowerVolume ;;
	115)	name=VolumeUp xkb=XF86AudioRaiseVolume ;;
	116)	name=Power xkb=XF86PowerOff ;;
	163)	name=NextSong xkb=XF86AudioNext ;;
	164)	name=PlayPause xkb=XF86AudioPlay ;;
	165)	name=PreviousSong xkb=XF86AudioPrev ;;
	166)	name=StopCD xkb=XF86AudioStop ;;
	71|72|73|75|76|77|79|80|81|82|83)
		# keypad: digits with NumLock, otherwise the keys of the cursor block
		if [ "$3" = 1 ]; then
			case $1 in
			71) char=7 ;; 72) char=8 ;; 73) char=9 ;;
			75) char=4 ;; 76) char=5 ;; 77) char=6 ;;
			79) char=1 ;; 80) char=2 ;; 81) char=3 ;;
			82) char=0 ;;
			83) if [ "$de" ]; then char=, xkb=KP_Separator; else char=. xkb=KP_Decimal; fi ;;
			esac
			[ -n "$xkb" ] || xkb=KP_$char
		else
			case $1 in
			71) name=KP_Home kbd=1B5B317E ;;
			72) name=KP_Up kbd=1B5B41 ;;
			73) name=KP_Prior kbd=1B5B357E ;;
			75) name=KP_Left kbd=1B5B44 ;;
			76) name=KP_Begin kbd=1B5B47 ;;
			77) name=KP_Right kbd=1B5B43 ;;
			79) name=KP_End kbd=1B5B347E ;;
			80) name=KP_Down kbd=1B5B42 ;;
			81) name=KP_Next kbd=1B5B367E ;;
			82) name=KP_Insert kbd=1B5B327E ;;
			83) name=KP_Delete kbd=1B5B337E ;;
			esac
		fi
		;;
	*)
		# letters in the order of their key codes 16 - 50 (US layout)
		letters="qwertyuiop....asdfghjkl.....zxcvbnm"
		[ "$de" ] && letters="qwertzuiop....asdfghjkl.....yxcvbnm"
		[ "$1" -ge 16 ] && [ "$1" -le 50 ] && char=$(echo "$letters" | cut -c$(($1 - 15)))
		[ "$char" = . ] && char=""
		[ -n "$char" ] && [ "$2" = 1 ] && char=$(echo "$char" | tr a-z A-Z)
		;;
	esac

	if [ -n "$char" ]; then
		kbd=$(printf '%02X' "'$char")
		name=$char
		[ -n "$xkb" ] || xkb=$char
	fi
	[ -n "$xkb" ] || xkb=$name
	[ -n "$name" ] || name=keycode_$1
}

# Read the keys of an input device and write "<name> KBD=<code> USBKBD=<keysym>"
# for every key press
#
# $1: the input device, e.g. /dev/input/event0
KbdReader() {
	exec 3< "$1" || return

	# struct input_event has 16 bytes for 32 bit programs, 24 bytes for 64 bit
	if [ "$(od -An -j4 -N1 -tu1 "$(command -v dd)" | tr -d ' ')" = 2 ]; then
		size=24 time=8
	else
		size=16 time=4
	fi

	shifted=0
	numlock=0
	while :; do
		set -- $(dd bs=$size count=1 <&3 2>/dev/null | od -An -v -tu2)
		[ $# -eq $((size / 2)) ] || break
		shift $time
		type=$1 code=$2 value=$3

		# EV_KEY, 1: pressed, 0: released, 2: repeated
		[ "$type" = 1 ] || continue
		case $code in
		42|54)	[ "$value" = 0 ] && shifted=0 || shifted=1; continue ;;
		69)	[ "$value" = 1 ] && numlock=$((1 - numlock)); continue ;;
		esac
		[ "$value" = 1 ] || continue

		KeyCodes "$code" "$shifted" "$numlock"
		codes="USBKBD=$xkb"
		[ -n "$kbd" ] && codes="KBD=$(printf '%16s' "$kbd" | tr ' ' 0) $codes"
		echo "$name $codes"
	done
}

# The keyboards (input devices with keys and LEDs, EV=120013) and the device
# of the usbkbd plugin
InputDevices() {
	{
		awk '/^H:/ { for (i = 2; i <= NF; i++) if ($i ~ /^event/) dev = $i }
		     /^B: EV=/ { if ($2 == "EV=120013") print "/dev/input/" dev }
		     /^$/ { dev = "" }' /proc/bus/input/devices
		[ -e /dev/usbkbd_event ] && echo /dev/usbkbd_event
	} | while read -r dev; do
		readlink -f "$dev"
	done | sort -u
}

# The remotes, which the running VDR uses: LIRC with --lirc, KBD with a
# terminal and without --no-kbd or --daemon, USBKBD with the usbkbd plugin
# (all, if VDR isn't found)
VdrRemotes() {
	pid=$(pidof vdr vdr.bin 2>/dev/null | cut -d' ' -f1)
	if [ -z "$pid" ] || [ ! -r "/proc/$pid/cmdline" ]; then
		echo "LIRC KBD USBKBD"
		return
	fi

	cmdline=" $(tr '\0' ' ' < "/proc/$pid/cmdline")"
	case $cmdline in
	*" --lirc"*) echo LIRC ;;
	esac
	case $cmdline in
	*" --no-kbd "*|*" -d "*|*" --daemon "*) ;;
	*)
		case $(readlink "/proc/$pid/fd/0") in
		/dev/tty*|/dev/pts/*|/dev/console) echo KBD ;;
		esac
		;;
	esac
	grep -q libvdr-usbkbd "/proc/$pid/maps" 2>/dev/null && echo USBKBD
}

StopReaders() {
	for pid in $READERS; do
		pkill -P "$pid" 2>/dev/null
		kill "$pid" 2>/dev/null
	done
	[ -f "$FIFO.irw" ] && kill "$(cat "$FIFO.irw")" 2>/dev/null
}

cleanup() {
	trap - EXIT INT TERM
	[ -n "$WATCHDOG" ] && kill "$WATCHDOG" 2>/dev/null
	StopReaders
	rm -f "$FIFO" "$FIFO.irw" "$STAMP"
	svdrp REMO on
	svdrp HITK Back
}
trap cleanup EXIT INT TERM

[ -n "$REMOTES" ] || REMOTES=$(echo $(VdrRemotes))

mkfifo "$FIFO" || exit 1
READERS=""

if [ "${REMOTES#*LIRC}" != "$REMOTES" ] && command -v irw >/dev/null; then
	{ irw 2>/dev/null & echo $! > "$FIFO.irw"; wait; } | while read -r code rep name remote; do
		# ignore the repeated keys
		[ "$rep" = "00" ] && echo "$name LIRC=$name"
	done > "$FIFO" &
	READERS="$READERS $!"
fi

if [ "${REMOTES#*KBD}" = "$REMOTES" ]; then
	set --
elif [ $# -eq 0 ]; then
	set -- $(InputDevices)
fi
for dev in "$@"; do
	KbdReader "$dev" > "$FIFO" &
	READERS="$READERS $!"
done

if [ -z "$READERS" ]; then
	{ echo "no keys of ${REMOTES:-any remote}"; i=1; while [ $i -lt $NLINES ]; do echo -; i=$((i + 1)); done; } > "$OUT"
	exit 1
fi

# no key for IDLE seconds stops the readers, so the loop ends
date +%s > "$STAMP"
while sleep 1; do
	if [ $(($(date +%s) - $(cat "$STAMP"))) -ge "$IDLE" ]; then
		StopReaders
		break
	fi
done &
WATCHDOG=$!

# always NLINES lines, so the action menu can read every state
{ echo "ready, Back twice ends"; i=1; while [ $i -lt $NLINES ]; do echo -; i=$((i + 1)); done; } > "$OUT"
svdrp REMO off

last=""
while read -r name codes; do
	date +%s > "$STAMP"

	# the keys of VDR for every remote, e.g. "Up (KBD), Up (USBKBD)"
	keys=""
	allkeys=" "
	for rc in $codes; do
		remote=${rc%%=*}
		code=${rc#*=}
		case " $REMOTES " in
		*" $remote "*) ;;
		*) continue ;;
		esac
		found=$(awk -v r="$remote." -v c="$code" 'index($1, r) == 1 && $2 == c { printf "%s ", substr($1, length(r) + 1) }' "$CONF")
		[ -n "$found" ] || continue
		keys="$keys${keys:+, }${found% } ($remote)"
		allkeys="$allkeys$found"
	done

	{ echo "$name -> ${keys:-not assigned}"; head -n $((NLINES - 1)) "$OUT"; } > "$OUT.new"
	mv "$OUT.new" "$OUT"

	case "$allkeys" in
	*" Back "*)
		[ "$last" = "Back" ] && break
		last="Back"
		;;
	*)
		last=""
		;;
	esac
done < "$FIFO"
