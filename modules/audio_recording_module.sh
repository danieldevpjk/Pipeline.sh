#!/usr/bin/env sh
#
# SPDX-License-Identifier: BUSL-1.1
# Copyright (c) 2025 Daniel Piják
#
# This file is part of Pipeline.sh
# See the LICENSE file in the project root for license details.
#
# Pipeline.sh™ and “Choose pipeline, choose freedom.™” are unregistered trademarks of Daniel Piják.
# See TRADEMARKS.md for more information
#
# This is an audio-recording, Pipeline.sh module
# It outputs 16000Hz sample rate, .wav audio files, which are the exact format needed for Pipeline.sh audio_transcription_module.sh
# Output audio files of this script are intended for later transcription to text

set -eu

# Entry variables
# All input variables below work only if --interactive (-i) isn't on!
OUTPUT_FILE=""

# OPTIONS --
DRIVER="" # --driver=X, -d X, example --driver=alsa
RECORDING_DEVICE="" # --recording-device=X, -r X, example --recording-device=hw (using arecord -L)
INTERACTIVE=0 # --interactive, -i

# Other variables
TERMUX_FLAG=0
COMMAND=

# Help function
usage() {
  cat <<EOF
This is a Pipeline.sh module used for audio recording into .wav, transcription-ready files

Usage: ./audio_recording_module.sh [options] [--] [OUTPUT_FILE]

Options:

  -h, --help                    Show this help and exit
  -v, --version                 Show the current Pipeline.sh version
  -i, --interactive             Run the script in interactive mode, bypassing the need for initial arguments
  -d X, --driver=X              Select a custom recording driver, bypassing the automatic driver detector
                                SUPPORTED DRIVERS: alsa, pulseaudio, pipewire, jack, avf, termux

  -r X, --recording-device=X    Select a custom PCM recording device, replacing the default device

Example usage: ./audio_recording_module.sh --driver=alsa --recording-device=default -- /home/user/Pipeline.sh/recordings/audio_recording.wav
EOF
}

# Version function
version() {
  cat <<EOF
Pipeline.sh™ — Choose pipeline, choose freedom.™

Version: 0.0.0-alpha.1

License: BUSL-1.1 (see ./LICENSE)
Change Date: 2029-08-30 -> AGPL-3.0-or-later
Trademarks: Pipeline.sh™ and “Choose pipeline, choose freedom.™” are unregistered trademarks of Daniel Piják.

Copyright (c) 2025 Daniel Piják
EOF
}

# parse args
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -v|--version) version; exit 0 ;;
    -i|--interactive) INTERACTIVE=1; shift ;;
    --driver=*) DRIVER=${1#*=}; shift ;;
    --recording-device=*) RECORDING_DEVICE=${1#*=}; shift ;;
    --driver)
    shift
    [ $# -gt 0 ] || { echo "Missing value for --driver"; usage; exit 2; }
    DRIVER="$1"; shift
    ;;
    -d)
    shift
    [ $# -gt 0 ] || { echo "Missing value for -d"; usage; exit 2; }
    DRIVER="$1"; shift
    ;;
    --recording-device)
    shift
    [ $# -gt 0 ] || { echo "Missing value for --recording-device"; usage; exit 2; }
    RECORDING_DEVICE="$1"; shift
    ;;
    -r)
    shift
    [ $# -gt 0 ] || { echo "Missing value for -r"; usage; exit 2; }
    RECORDING_DEVICE="$1"; shift
    ;;
    --) shift; break ;;                # end of options
    -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
    *)  break ;;                        # first positional
  esac
done

if [ "$INTERACTIVE" -eq 0 ]; then
  OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
fi

# Validate if output file was included in non-interactive mode
if [ "$INTERACTIVE" -eq 0 ]; then
    [ -n "$OUTPUT_FILE" ] || { usage; exit 1; }
fi

if [ -n "$DRIVER" ]; then
  case "$DRIVER" in
    alsa|pulseaudio|pipewire|jack|avf|termux) printf '\nProceeding with your custom driver: %s\n\n' "$DRIVER" ;;
    *) printf '\nERROR: Invalid driver: %s\n\n' "$DRIVER" >&2; usage; exit 1 ;;
  esac
fi

if [ "$INTERACTIVE" -eq 1 ]; then
    clear
    printf "Hello, you have chosen to run audio_recording_module.sh in interactive mode.\n"
    printf "Text prompts will guide you through the entire script.\n\n"
    printf "Press enter to continue: \n"
    read -r yn
    clear

    while :;do
        printf "You will now enter full path to the directory, where you want to save the output audio recording of this script and a name for the audio file.\n\n"

        while :; do
            AUDIODIR=""
            printf 'Enter full path to the directory where you want to save the audio recording:\n'
            read -r AUDIODIR
            if [ ! -d "$AUDIODIR" ]; then
                printf 'Directory does not exist—create it? [y/N]\n'
                read -r yn
                case "$yn" in
                    [Yy]*)
                    mkdir -p "$AUDIODIR"
                    break
                    ;;
                    *)
                    printf 'Aborting.\n'
                    sleep 2
                    clear
                    ;;
                esac
            else
                break
            fi
        done

        printf '\nEnter a name for the audio recording file (no extension and no spaces):\n> '
        read -r AUDIONAME

        OUTPUT_FILE="$AUDIODIR/${AUDIONAME}.wav"
        printf '\nYour audio recording will be saved as: %s.\n' "$OUTPUT_FILE"
        printf "\nDo you wish to proceed with your choice? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*)
            printf "\nSaving your choice...\n"
            mkdir -p "$AUDIODIR"
            sleep 3
            break
            ;;
            *)
            clear
            ;;
        esac
    done
    clear

fi

# Begin script

if [ -z "$RECORDING_DEVICE" ]; then
    printf "\nProceeding with default recording devices...\n\n"
    RECORDING_DEVICE_1="default"
    RECORDING_DEVICE_JACK="ffmpeg"
    RECORDING_DEVICE_2=":0"
    RECORDING_DEVICE_TERMUX="-"
else
    printf '\nSetting a custom recording device per user'\''s request: %s\n\n' "$RECORDING_DEVICE"
    RECORDING_DEVICE_1="$RECORDING_DEVICE"
    RECORDING_DEVICE_JACK="$RECORDING_DEVICE"
    RECORDING_DEVICE_2="$RECORDING_DEVICE"
    RECORDING_DEVICE_TERMUX="$RECORDING_DEVICE"
fi

if [ -z "$DRIVER" ]; then
    printf "\nRunning audio driver autodiscovery script...\n\n"
    probe_alsa() {
        arecord -l >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            COMMAND="ffmpeg -f alsa -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_1\" \"$OUTPUT_FILE\""
            return 0 
        else
            return 1
        fi
    }

    probe_pulseaudio() {
        pactl --version >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            COMMAND="ffmpeg -f pulse -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_1\" \"$OUTPUT_FILE\""
            return 0
        else
            return 1
        fi
    }

    probe_pipewire() {
        type pw-cli >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            COMMAND="ffmpeg -f pulse -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_1\" \"$OUTPUT_FILE\""
            return 0
        else
            return 1
        fi
    }

    probe_jack() {
        type jack_lsp >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            COMMAND="ffmpeg -f jack -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_JACK\" \"$OUTPUT_FILE\""
            return 0
        else
            return 1
        fi
    }

    probe_avf() {
        type ffmpeg >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            if ffmpeg -hide_banner -formats 2>&1 | grep -q avfoundation; then
                COMMAND="ffmpeg -f avfoundation -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_2\" \"$OUTPUT_FILE\""
                return 0
            else
                return 1
            fi
        else
            return 1
        fi
    }

    probe_termux() {
        type termux-audio-record >/dev/null 2>&1;
        if [ $? -eq 0 ]; then
            COMMAND="termux-audio-record --stream | ffmpeg -f s16le -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_TERMUX\" \"$OUTPUT_FILE\""
            TERMUX_FLAG=1
            return 0
        else
            return 1
        fi
    }

    COMMAND=
    i=1
    while [ "$i" -le 6 ]; do
        # Switch between scenarios until all drivers are probed
        case "$i" in
            1)
            if probe_pulseaudio; then
                break
            fi
            ;;
            2)
            if probe_avf; then
                break
            fi
            ;;
            3)
            if probe_pipewire; then
                break
            fi
            ;;
            4)
            if probe_jack; then
                break
            fi
            ;;
            5)
            if probe_alsa; then
                break
            fi
            ;;
            6)
            if probe_termux; then
                break
            fi
            ;;
            *)
            echo "ERROR: couldn't find an input driver!" >&2
            exit 1
            ;;
        esac
        # Add +1
        i=$((i + 1))
    done

else
    printf '\nSetting up user-requested custom driver (%s)...\n\n' "$DRIVER"
    case "$DRIVER" in
        alsa)
        COMMAND="ffmpeg -f alsa -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_1\" \"$OUTPUT_FILE\""
        ;;
        pulseaudio|pipewire)
        COMMAND="ffmpeg -f pulse -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_1\" \"$OUTPUT_FILE\""
        ;;
        jack)
        COMMAND="ffmpeg -f jack -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_JACK\" \"$OUTPUT_FILE\""
        ;;
        avf)
        COMMAND="ffmpeg -f avfoundation -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_2\" \"$OUTPUT_FILE\""
        ;;
        termux)
        COMMAND="termux-audio-record --stream | ffmpeg -f s16le -ac 1 -ar 16000 -i \"$RECORDING_DEVICE_TERMUX\" \"$OUTPUT_FILE\""
        TERMUX_FLAG=1
        ;;
        *)
        printf "\nYou have selected an invalid custom driver.\n"
        printf "Valid drivers are: alsa, pulseaudio, pipewire, jack, avf, termux.\n"
        printf "Please consider running the script again with an existing driver, or the --driver option off for driver autodiscovery.\n\n"
        printf 'ERROR: Invalid driver selected, aborting.' >&2
        exit 1
    esac
fi

printf '\nAbout to record to: %s\n' "$OUTPUT_FILE"
sleep 3
if [ "$TERMUX_FLAG" -eq 1 ]; then
    printf 'Recording… press Ctrl+c to stop and save.\n\n'
else
    printf 'Recording… press q to stop and save.\n\n'
fi
sleep 1

set +eu

# If autodiscovery didn't set a command, bail out clearly
if [ -z "$COMMAND" ]; then
  printf '\nERROR: No supported input driver detected (pulseaudio/pipewire/alsa/jack/avfoundation/termux).\n\n' >&2
  exit 1
fi

# After this command, audio recording is saved and recorded
eval "$COMMAND"

printf "\nDone\n\n"

if [ -f "$OUTPUT_FILE" ]; then
  printf '\nThe audio recording was successfully generated at: %s\n' "$OUTPUT_FILE"
  printf 'Script finished successfully, aborting.\n' >&2
  exit 0
else
  printf "\nSomething went wrong and the audio recording was not generated.\n"
  printf "The script will now exit without recording the audio.\n"
  printf "Consider evaluating your choice of options and consulting with the README.md manual or an AI assistant.\n"
  printf 'Script failed generating an output file, aborting.\n' >&2
  exit 1
fi