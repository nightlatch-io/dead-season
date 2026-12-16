#!/bin/sh
# Builds assets/audio/*.ogg from CC0 recordings kept in raw_assets/sfx (gitignored).
# Sources (all CC0, see CREDITS.md): Kenney RPG and Interface sounds, the Free
# Firearm Sound Library, "Zombies Sound Pack" and "RPG Sound Pack" from OpenGameArt.
# Every effect is trimmed, faded and normalised to a set loudness so the mix is
# even; a name_2, name_3 ... file is a variant picked at random when played.
set -e
cd "$(dirname "$0")/.."
F=${FFMPEG:-/usr/lib/jellyfin-ffmpeg/ffmpeg}
R=raw_assets/sfx
O=assets/audio
mk() { # src dst target-rms-dB [extra filters]
	pre="aformat=channel_layouts=mono,silenceremove=start_periods=1:start_threshold=-40dB,${4:-anull}"
	# measure, then set the level by RMS (loudnorm misbehaves on clips under 3 s)
	mean=$($F -i "$R/$1" -af "$pre,volumedetect" -f null - 2>&1 | sed -n 's/.*mean_volume: \(-*[0-9.]*\) dB.*/\1/p')
	gain=$(awk "BEGIN{print $3 - ($mean)}")
	$F -y -loglevel error -i "$R/$1" -af "$pre,volume=${gain}dB,alimiter=limit=0.89:level=false,afade=t=in:d=0.004" -ac 1 -ar 44100 -c:a libvorbis -q:a 5 "$O/$2.ogg"
}
cut() { # src dst loudness seconds
	mk "$1" "$2" "$3" "atrim=0:$4,afade=t=out:st=$(awk "BEGIN{print $4*0.5}"):d=$(awk "BEGIN{print $4*0.5}")"
}
find assets/audio -maxdepth 1 \( -name '*.wav' -o -name '*.wav.import' -o -name '*.ogg' -o -name '*.ogg.import' \) -delete
# combat
cut firearms/1911/A_34P.wav gunshot -17 1.8
cut firearms/1911/A_42P.wav gunshot_2 -17 1.8
cut firearms/Mossberg/N_26P.wav shotgun -16 2.2
cut firearms/Mossberg/N_30P.wav shotgun_2 -16 2.2
mk rpg_pack/battle/swing.wav swing -25
mk rpg_pack/battle/swing2.wav swing_2 -25
mk rpg_pack/battle/swing3.wav swing_3 -25
mk kenney_rpg/chop.ogg hit -21
mk kenney_rpg/knifeSlice.ogg hit_2 -21
mk kenney_rpg/knifeSlice2.ogg hit_3 -21
mk kenney_rpg/drawKnife1.ogg bow -25
# zombies
i=1; for z in 16 17 18 21; do n=groan1; [ $i -gt 1 ] && n=groan1_$i; mk zombies/zombie-$z.wav $n -23; i=$((i+1)); done
i=1; for z in 12 15 19 20; do n=groan2; [ $i -gt 1 ] && n=groan2_$i; mk zombies/zombie-$z.wav $n -23; i=$((i+1)); done
i=1; for z in 1 8 9 23; do n=groan3; [ $i -gt 1 ] && n=groan3_$i; mk zombies/zombie-$z.wav $n -23; i=$((i+1)); done
mk zombies/zombie-24.wav zombie_die -21
mk zombies/zombie-11.wav zombie_die_2 -21
mk zombies/zombie-5.wav zombie_die_3 -21
# movement and world
i=1; for s in 00 02 04 06 08; do n=step; [ $i -gt 1 ] && n=step_$i; mk kenney_rpg/footstep$s.ogg $n -31; i=$((i+1)); done
mk kenney_rpg/doorOpen_1.ogg door -25
mk kenney_rpg/doorOpen_2.ogg door_2 -25
mk kenney_rpg/handleSmallLeather.ogg pickup -27
mk kenney_rpg/handleSmallLeather2.ogg pickup_2 -27
mk kenney_rpg/cloth2.ogg eat -27
mk rpg_pack/inventory/bottle.wav drink -27
mk kenney_rpg/metalPot1.ogg hammer -24
mk kenney_rpg/metalPot2.ogg hammer_2 -24
mk kenney_rpg/metalLatch.ogg build_done -23
mk bell_synth.wav bell -25
# interface: soft, short, quieter than everything else
mk kenney_ui/tick_002.ogg ui_move -33
mk kenney_ui/select_002.ogg ui_accept -31
mk kenney_ui/back_002.ogg ui_back -32
echo "sfx installed"
