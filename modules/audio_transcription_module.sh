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
# This is an audio-to-text, Pipeline.sh, transcription module
# It takes in a .wav audio file and uses whisper.cpp transcription engine, to turn it into text
# This standalone module accepts only existing, properly formatted .wav audio files
# In this module is also included a hunspell spellchecking module, which throws the user into an optional, interactive spellchecking session

set -eu

# Entry variables
INPUT_FILE=""
RECORDING_LANG="cs" # or "en"
MODELSELECT="models/ggml-medium.bin"
OUTPUT_FILE=""

# OPTIONS --
SKIP_SPELLCHECK=0
INTERACTIVE=0

# Help function
usage() {
  cat <<EOF
Usage: ./audio_transcription_module.sh [options] [--] [INPUT_FILE] [RECORDING_LANG] [MODELSELECT] [OUTPUT_FILE]

Options:

  -h, --help           Show this help and exit
  -v, --version        Show the current Pipeline.sh version
  -n, --no-spellcheck  Skip hunspell spellchecking
  -i, --interactive    Runs the script in interactive mode, bypassing the need for initial arguments

Example usage: ./audio_transcription_module.sh --no-spellcheck -- /home/user/Pipeline.sh/recordings/audio_recording.wav cs models/ggml-medium.bin /home/user/Pipeline.sh/transcriptions/audio_transcript
NOTE: Do not include a file extension (for example: .txt) at the end of the output file!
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
    -n|--no-spellcheck) SKIP_SPELLCHECK=1; shift ;;
    -i|--interactive)  INTERACTIVE=1; shift ;;
    --) shift; break ;;                # end of options
    -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
    *)  break ;;                        # first positional
  esac
done

if [ "$INTERACTIVE" -eq 0 ]; then
  INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
  RECORDING_LANG="${1:-$RECORDING_LANG}"; [ $# -gt 0 ] && shift || true
  MODELSELECT="${1:-$MODELSELECT}";     [ $# -gt 0 ] && shift || true
  OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
fi

# Validate if input file was included in non-interactive mode
if [ "$INTERACTIVE" -eq 0 ]; then
    [ -n "$INPUT_FILE" ] && [ -f "$INPUT_FILE" ] && [ -n "$OUTPUT_FILE" ] || { usage; exit 1; }
fi

if [ "$INTERACTIVE" -eq 1 ]; then
    printf "Hello, you decided to run audio_transcription_module.sh in interactive mode.\n"
    printf "You will be prompted for each option interactively throughout the script.\n\n"

    # Prompt for input file
    printf "Enter full path to the .wav audio recording (including the recording file itself), which you want to transcribe into text (including the .wav extension, no spaces): \n"
    read -r INPUT_FILE
    printf "\n"

    # Language prompt (loop until valid)
    RECORDING_LANG=
    while :; do
        printf 'What language is the recording recorded in? Type "en" for English or "cs" for Czech: \n'
        read -r RECORDING_LANG
        case "$RECORDING_LANG" in
            en|EN) RECORDING_LANG=en; printf '\nSetting transcription language to en…\n\n'; break ;;
            cs|CS) RECORDING_LANG=cs; printf '\nSetting transcription language to cs…\n\n'; break ;;
            *)     printf '\nPlease type exactly "en" or "cs".\n'; clear ;;
        esac
    done

    printf 'Enter full path to the directory where you want to save the transcription:\n'
    read -r TRANSDIR

    if [ ! -d "$TRANSDIR" ]; then
        printf 'Directory does not exist—create it? [y/N]\n'
        read -r yn
        case "$yn" in
            [Yy]*) mkdir -p "$TRANSDIR" ;;
            *)  printf 'Aborting.\n' >&2; exit 1 ;;
        esac
    fi

    printf 'Enter a name for the transcription (no extension and no spaces):\n> '
    read -r TRANSNAME
    printf "\n\n"

    # 3) Compose the full output filename
    OUTPUT_FILE="$TRANSDIR/$TRANSNAME"
    printf 'Transcription will be saved as: %s.txt\n\n' "$OUTPUT_FILE"
fi

# Run whisper.cpp transcription engine
PREVDIR="$PWD"
cd ..
cd whisper.cpp
./build/bin/whisper-cli -m "$MODELSELECT" -l "$RECORDING_LANG" -f "$INPUT_FILE" -otxt -of "$OUTPUT_FILE"
cd "$PREVDIR"

# Check if the transcription was successfully generated
set +eu
if [ -f "${OUTPUT_FILE}.txt" ]; then
    printf "Transcription saved successfully at: %s\n" "${OUTPUT_FILE}.txt"
else
    printf 'Transcription file missing or empty. Aborting.\n' >&2
    exit 1
fi
set -eu
# Transcription finished

# Run hunspell for spell checking

if [ "$SKIP_SPELLCHECK" -eq 1 ]; then
    printf "Finished transcription, exiting...\n" >&2
    exit 0
else
    sleep 1
    printf "\nRunning spell checker...\n"
    sleep 5

    SPELLCHECKLANG=
    case "$RECORDING_LANG" in
        en|EN) SPELLCHECKLANG="en_US" ;;
        cs|CS) SPELLCHECKLANG="cs_CZ" ;;
        *) printf "Failed to set hunspell language, aborting..."; exit 1 ;;
    esac

    if hunspell -d "$SPELLCHECKLANG" -i UTF-8 -l "${OUTPUT_FILE}.txt" | grep -q .; then
        printf "Spelling errors were found. This is very common, because the model isn't accurate every time.\nIt's recommended to fix spelling errors only if the error rate is very high.\n"
        printf "Do you want to proceed with manually fixing the spelling errors? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*) ;;
            *)
	    printf "\nFound spelling errors: \n\n"
            hunspell -d "$SPELLCHECKLANG" -i UTF-8 -l "${OUTPUT_FILE}.txt"     
	    printf '\nAborting.\n' >&2
	    exit 1
	    ;;
        esac
        printf "\nYou are now being forwarded into hunspell interactive mode...\n"
        sleep 1
        hunspell -d "$SPELLCHECKLANG" -i UTF-8 "${OUTPUT_FILE}.txt"
        printf "You have now exited hunspell interactive mode, proceeding...\n"
    else
        printf "No spelling errors were found.\n"
    fi
    printf "\nFinished spellchecking, exiting...\n" >&2
    exit 0
    # Hunspell finished
fi
