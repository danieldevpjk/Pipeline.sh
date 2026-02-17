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
# This is a text-to-notes, Pipeline.sh, notes generation module
# It takes in a .txt text, or a text audio transcript and uses an ollama non-reasoning model (default is qwen3:8b with --think=false) in tandem with a reasoning model (default is qwen3:8b --think=true), to create bullet point, concise and objective notes.
# The script works by chunking large texts into small, configurable prompts, which then slowly build up the notes.
# It uses a chunking step, bullet point generation step, header generation step, chunk unification step and a final polish step, producing concise and coherent, factual notes.
# This standalone module accepts many different types of text documents, from scientific articles to entire books, however it was built primarily for text audio transcript summarization (notes generation).
# For best results, input only .txt text files.
# For now, the script supports Czech only, with English coming in future updates.

set -eu

# INPUT VARIABLES
# All input variables below work only if --interactive (-i) isn't on!
INPUT_FILE=""
MODEL="qwen3:8b"
OUTPUT_FILE=""
THEMES_MODEL="qwen3:8b"

# OPTIONS --
# WARNING: some options (mainly the --custom-model option) might break the script!
# If your script fails to run due to ollama issues, consider running the script without these options enabled.
CHUNK_BYTES=10000 # --chunk-bytes, -b
VERBOSE=0 # --verbose, -e
INTERACTIVE=0 # --interactive, -i
CUSTOM_MODEL=0 # --custom-model, -c
CUSTOM_THEMES_MODEL=0 # --themes-model, -t
VISIBLE_THINK=0 # --visible-think, -w
SKIP_QWEN_CHECK=0 # --skip-qwen-check, -s

# Help function
usage() {
  cat <<EOF
This script is a text-to-notes, Pipeline.sh translation engine module, built for text notes generation from audio transcripts and other texts
For further information, please consult README.md

Usage: ./notes_generator_module.sh [options] [--] [INPUT_FILE] [MODEL] [OUTPUT_FILE] [THEMES_MODEL]

Options:

  -h, --help                Show this help and exit
  -v, --version             Show the current Pipeline.sh version
  -i, --interactive         Run the script in interactive mode, bypassing the need for initial arguments
  -e, --verbose             Turn on the --verbose option in ollama, which outputs useful information about your notes generation process for debug
                            (NOTE: The --verbose ollama option in this context pollutes the output notes file, so the notes generation may fail)

  -c, --custom-model        Make the user supply a custom model for bullets/reduce/polish steps, used with --think=false
  -t, --themes-model        Make the user supply a custom model for heading discovery, must support --think=true
  -w, --visible-think       Remove the --hidethinking flag and make the model paste its entire thought process into the OUTPUT_FILE, great for prompt debugging
  -b N, --chunk-bytes=N     Select the size of the split chunks in bytes, which are later composed into the final notes (DEFAULT=10000)             
  -s, --skip-qwen-check     Skip the process of checking if the qwen3:8b model is installed on this system through ollama, which is the default model used for notes generation

Example usage: ./notes_generator_module.sh --visible-think --verbose --chunk-bytes=10000 -- /home/user/Pipeline.sh/transcripts/lecture_transcript.txt /home/user/Pipeline.sh/notes/lecture_notes.txt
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
    -e|--verbose) VERBOSE=1; shift ;;
    -i|--interactive)  INTERACTIVE=1; shift ;;
    -c|--custom-model) CUSTOM_MODEL=1; shift ;;
    -t|--themes-model) CUSTOM_THEMES_MODEL=1; shift ;;
    -w|--visible-think) VISIBLE_THINK=1; shift ;;
    -s|--skip-qwen-check) SKIP_QWEN_CHECK=1; shift ;;
    --chunk-bytes=*) CHUNK_BYTES=${1#*=}; shift ;;
    --chunk-bytes)
    shift
    [ $# -gt 0 ] || { echo "Missing value for --chunk-bytes"; usage; exit 2; }
    CHUNK_BYTES="$1"; shift
    ;;
    -b)
    shift
    [ $# -gt 0 ] || { echo "Missing value for -b"; usage; exit 2; }
    CHUNK_BYTES="$1"; shift
    ;;
    --) shift; break ;;                # end of options
    -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
    *)  break ;;                        # first positional
  esac
done

if [ "$INTERACTIVE" -eq 0 ]; then
    if [ "$CUSTOM_MODEL" -eq 1 ] && [ "$CUSTOM_THEMES_MODEL" -eq 1 ]; then
        INPUT_FILE="${1:-$INPUT_FILE}";              [ $# -gt 0 ] && shift || true
        MODEL="${1:-$MODEL}";                        [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";            [ $# -gt 0 ] && shift || true
        THEMES_MODEL="${1:-$THEMES_MODEL}";          [ $# -gt 0 ] && shift || true
    elif [ "$CUSTOM_MODEL" -eq 1 ]; then
        INPUT_FILE="${1:-$INPUT_FILE}";              [ $# -gt 0 ] && shift || true
        MODEL="${1:-$MODEL}";                        [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";            [ $# -gt 0 ] && shift || true
    elif [ "$CUSTOM_THEMES_MODEL" -eq 1 ]; then
        INPUT_FILE="${1:-$INPUT_FILE}";              [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";            [ $# -gt 0 ] && shift || true
        THEMES_MODEL="${1:-$THEMES_MODEL}";           [ $# -gt 0 ] && shift || true
    else
        INPUT_FILE="${1:-$INPUT_FILE}";              [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";            [ $# -gt 0 ] && shift || true
    fi
fi

# Validate if input file, output file, model and themes model was included in non-interactive mode
if [ "$INTERACTIVE" -eq 0 ]; then
    [ -n "$INPUT_FILE" ] && [ -f "$INPUT_FILE" ] && [ -n "$MODEL" ] && [ -n "$OUTPUT_FILE" ] && [ -n "$THEMES_MODEL" ] || { usage; exit 1; }
fi

# Download qwen3:8b, if not installed already
if [ "$SKIP_QWEN_CHECK" -eq 0 ]; then
    printf "Checking if the qwen3:8b AI model is installed through ollama...\n"
    if ollama list | grep -q -- qwen3:8b; then
        printf "qwen3:8b is already installed, skipping...\n\n"
    else
        printf "The default model (qwen3:8b) doesn't exist on this machine, installing through ollama...\n"
        printf "Pulling qwen3:8b...\n\n"
        ollama pull qwen3:8b
        if ollama list | grep -q -- qwen3:8b; then
            printf "\nSuccessfully pulled qwen3:8b.\n"
        else
            printf "\nError, failed to pull qwen3:8b, please install qwen3:8b manually through ollama and then run the script again.\n\n"
            printf 'Aborting.\n' >&2
            exit 1
        fi
    fi
elif [ "$SKIP_QWEN_CHECK" -eq 1 ] && { [ "$CUSTOM_MODEL" -eq 0 ] || [ "$CUSTOM_THEMES_MODEL" -eq 0 ]; }; then
    if ! ollama list | grep -q -- qwen3:8b; then
        printf "You have selected the --skip-qwen-check (-s) option without the --custom-model (-c), or the --custom-themes-model (-t) option (or both) when running the script.\n"
        printf "This would be fine if the qwen3:8b model already existed on your system, however it doesn't, so the script will fail.\n"
        printf "Please run the --skip-qwen-check (-s) option with the --custom-model (-c) and --custom-themes-model (-t) options and supply your own model, or run the script without the --skip-qwen-check option to install the qwen3:8b ollama model.\n"
        printf '\nAborting.\n' >&2
        exit 1
    fi
fi


if [ "$INTERACTIVE" -eq 1 ]; then
    clear
    printf "Hello, you have chosen to run notes_generator_module.sh in interactive mode.\n"
    printf "Text prompts will guide you through the entire script.\n\n"
    printf "Press enter to continue: \n"
    read -r yn
    
    while :; do
        if [ "$CUSTOM_MODEL" -eq 1 ]; then
            printf "\nYou have selected the --custom-model option when running the script.\n"
            printf "Please enter your custom AI model (ollama only): \n"
            read -r MODEL
            # Check if the model exists
            if ollama list | grep -q -- "$MODEL"; then
                printf '\nYou have successfully selected an existing ollama model: %s\n' "$MODEL"
                printf "Do you wish to continue with your choice? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    break
                    ;;
                    *)
                    printf "\n\nReloading model selector...\n"
                    sleep 3
                    ;;
                esac
            else
                printf '\nThe ollama model you have selected (%s), doesn'\''t exist on this device.\n' "$MODEL"
                printf "Do you wish to select a new model (Y/y)? Or continue with the default (N/n)? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    printf "\n\nReloading model selector...\n"
                    sleep 3
                    ;;
                    *)
                    printf "\nProceeding with the default model (qwen3:8b)...\n"
                    MODEL="qwen3:8b"
                    break
                    ;;
                esac
            fi
        else
            break
        fi
        clear
    done

    while :; do
        if [ "$CUSTOM_THEMES_MODEL" -eq 1 ]; then
            # Elaborate that this is a different model prompt from the CUSTOM_MODEL prompt, so that users won't think that the script is looping
            if [ "$CUSTOM_MODEL" -eq 1 ]; then
                printf "\nYou seem to have ALSO selected the --custom-themes-model option, along with the --custom-model option when running the script.\n"
            else
                printf "\nYou have selected the --custom-themes-model option when running the script.\n"
            fi
            printf "Please enter your custom THEMES (Must be a reasoning model which supports the --think=true flag!) AI model (ollama only): \n"
            read -r THEMES_MODEL
            # Check if the model exists
            if ollama list | grep -q -- "$THEMES_MODEL"; then
                printf '\nYou have successfully selected an existing ollama model: %s\n' "$THEMES_MODEL"
                printf "Do you wish to continue with your choice? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    break
                    ;;
                    *)
                    printf "\n\nReloading model selector...\n"
                    sleep 3
                    ;;
                esac
            else
                printf '\nThe ollama model you have selected (%s), doesn'\''t exist on this device.\n' "$THEMES_MODEL"
                printf "Do you wish to select a new model (Y/y)? Or continue with the default (N/n)? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    printf "\n\nReloading model selector...\n"
                    sleep 3
                    ;;
                    *)
                    printf "\nProceeding with the default model (qwen3:8b)...\n"
                    THEMES_MODEL="qwen3:8b"
                    break
                    ;;
                esac
            fi
        else
            break
        fi
        clear
    done
    
    while :;do
        printf "\nYou are now going to be asked to enter full paths to the input text file and the output, text notes file...\n\n"

        while :; do
            printf "First, please enter full path to the text file, which you want to create the notes from (with extension, no spaces; for example: /home/user/transcripts/transcript-text.txt): \n"
            read -r INPUT_FILE
            if [ -f "$INPUT_FILE" ]; then
                printf '\nYour input file (%s) was successfully located on your computer, do you wish to continue with your choice? [y/N]\n' "$INPUT_FILE"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    break
                    ;;
                    *)
                    clear
                    ;;
                esac
            else
                printf '\nYour input file (%s) doesn'\''t exist on this machine, do you wish to enter a new file? [y/N]\n' "$INPUT_FILE"
                read -r yn
                case "$yn" in
                    [Yy]*) clear ;;
                    *) printf 'Aborting.\n' >&2; exit 1 ;;
                esac
            fi
        done
        clear

        printf "You will now enter the full path to the directory, where you want to save the output text notes of this script and a name for the text file.\n\n"

        while :; do
            NOTESDIR=""
            printf 'Enter full path to the directory where you want to save the text notes:\n'
            read -r NOTESDIR
            if [ ! -d "$NOTESDIR" ]; then
                printf 'Directory does not exist—create it? [y/N]\n'
                read -r yn
                case "$yn" in
                    [Yy]*)
                    mkdir -p "$NOTESDIR"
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

        printf '\nEnter a name for the text notes file (no extension and no spaces):\n> '
        read -r NOTESNAME

        OUTPUT_FILE="$NOTESDIR/${NOTESNAME}.txt"
        printf '\nYour text notes will be saved as: %s.\n' "$OUTPUT_FILE"
        printf "\nDo you wish to proceed with your choice? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*)
            printf "\nSaving your choice...\n"
            mkdir -p "$NOTESDIR"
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

if [ "$VISIBLE_THINK" -eq 0 ]; then
    HIDE_THINK="--hidethinking"
else
    HIDE_THINK=""
fi

printf "Creating chunking logic...\n\n"
sleep 3

export LANG="${LANG:-cs_CZ.UTF-8}"
export LC_ALL="${LC_ALL:-cs_CZ.UTF-8}"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT INT HUP TERM
CHUNKDIR="$WORK/chunks"; mkdir -p "$CHUNKDIR"

# --- 1) Chunk transcript (GNU split preferred; BSD awk fallback) ---
if split --version >/dev/null 2>&1; then
  split -C "$CHUNK_BYTES" -d --additional-suffix=.part "$INPUT_FILE" "$CHUNKDIR/chunk_"
else
  awk -v max="$CHUNK_BYTES" -v pre="$CHUNKDIR/chunk_" -v suf=".part" '
    function flush(){ if (L>0){ fn=sprintf("%s%02d%s",pre,idx,suf); print B > fn; close(fn); idx++; B=""; L=0 } }
    { line=$0 ORS; if (L+length(line)>max) flush(); B=B line; L+=length(line) }
    END { flush() }
  ' "$INPUT_FILE"
fi
set +e; CNT=$(ls "$CHUNKDIR"/chunk_*.part 2>/dev/null | wc -l | tr -d ' '); set -e
[ "$CNT" -ge 1 ] || { echo "No chunks created"; exit 1; }
[ "$VERBOSE" = 1 ] && echo "Chunks: $CNT"

printf "\nDone\n\n"

# --- 2) Map: per-chunk bullets ---
printf "\nGenerating bullet point notes...\n\n"
PARTIAL="$WORK/partials.txt"; : > "$PARTIAL"
n=0
for c in "$CHUNKDIR"/chunk_*.part; do
  n=$((n+1))
  [ "$VERBOSE" = 1 ] && echo "[$n/$CNT] Summarizing $(basename "$c") ..."
  CONTENT=$(cat "$c")
  PROMPT=$(cat <<EOF
Úkol: Z následujícího českého textu vytvoř stručné, faktické poznámky v odrážkách.
Pravidla:
- Piš pouze odrážky začínající "- " (jeden bod na řádek), bez komentářů.
- Zahrň čísla, procenta, data a jednotky, pokud jsou v textu.
- ČÍSLA/JEDNOTKY/DATA PŘEPISUJ PŘESNĚ, BEZ ZMĚNY (žádné zaokrouhlování).
- Pokud je věta s číslem/jednotkou krátká (≤ 160 znaků) a srozumitelná sama o sobě, můžeš ji uvést DOSLOVA v uvozovkách jako jednu odrážku.
- Jinak napiš vlastní stručnou odrážku, ale zachovej čísla/jednotky přesně, jak jsou v originálu.
- Neopakuj se, nehalucinuj nové hodnoty. Psaní česky.
- Zahrň konkrétní čísla a podíly (např. „méně než 20 %“), lokality, výhody/nevýhody, dopady na ceny.
- Nepoužívej vágní fráze; piš konkrétní tvrzení s podmětem a slovesem.
- Zahrň VEŠKERÁ fakta nebo tvrzení, která obsahují data, metriky, hodnoty nebo jiná konkrétní čísla (příklad: TEXT: V roce 2021 vzrostla inflace o 9%, TVOJE POZNÁMKY: - V roce 2021 vzrostla inflace o 9%)
- Pokud se někde v textu vyskytne fakt nebo tvrzení, které je podpořeno zdrojem, VŽDY ZDROJ ZAHRŇ do poznámek spolu s faktem/tvrzením.

Text:
"""
$CONTENT
"""
EOF
)
  if [ "$VERBOSE" = 1 ]; then
    ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} --verbose "$PROMPT" | tee -a "$PARTIAL" >/dev/null
    printf "\n" | tee -a "$PARTIAL" >/dev/null
  else
    ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} "$PROMPT" >> "$PARTIAL"
    printf "\n" >> "$PARTIAL"
  fi
done

printf "\nDone\n\n"

# --- 3) Auto themes ---
printf "\nGenerating themed section headings...\n\n"
THEMES_PROMPT=$(cat <<'EOF'
Na základě následujících českých odrážek navrhni 5–9 krátkých názvů tematických sekcí,
které co nejlépe pokrývají obsah. Vrať pouze seznam názvů, každý na nový řádek, se třemi hash (#) symboly před začátkem každého názvu (příklad: ### Název sekce):
EOF
)
if [ "$VERBOSE" = 1 ]; then
  { printf '%s\n\n' "$THEMES_PROMPT"; cat "$PARTIAL"; } \
    | ollama run "$THEMES_MODEL" --think=true ${HIDE_THINK:+$HIDE_THINK} --verbose | tee "$WORK/themes.txt" >/dev/null
else
  { printf '%s\n\n' "$THEMES_PROMPT"; cat "$PARTIAL"; } \
    | ollama run "$THEMES_MODEL" --think=true ${HIDE_THINK:+$HIDE_THINK} > "$WORK/themes.txt"
fi

printf "\nDone\n\n"

# --- 4) Reduce (group under discovered themes, dedupe, clean) ---
printf "\nAssembling notes from chunks...\n\n"
if [ "$VERBOSE" = 1 ]; then
  {
    printf '%s\n\n' "Slouč následující české odrážky do přehledného výstupu s podnadpisy."
    printf '%s\n'   "Použij pouze TYTO názvy sekcí (nic nepřidávej, nic neubírej); sekci vynech, pokud nemá obsah."
    printf '%s\n\n' "U každé sekce napiš 2–6 faktických odrážek začínajících '- '. Neopakuj stejné informace, oprav pravopis."
    echo "Povolené názvy sekcí:"; cat "$WORK/themes.txt"; echo
    echo "Odrážky ke sloučení:";  cat "$PARTIAL"
  } | ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} --verbose | tee "$WORK/merged.txt" >/dev/null
else
  {
    printf '%s\n\n' "Slouč následující české odrážky do přehledného výstupu s podnadpisy."
    printf '%s\n'   "Použij pouze TYTO názvy sekcí (nic nepřidávej, nic neubírej); sekci vynech, pokud nemá obsah."
    printf '%s\n\n' "U každé sekce napiš 2–6 faktických odrážek začínajících '- '. Neopakuj stejné informace, oprav pravopis."
    echo "Povolené názvy sekcí:"; cat "$WORK/themes.txt"; echo
    echo "Odrážky ke sloučení:";  cat "$PARTIAL"
  } | ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} > "$WORK/merged.txt"
fi

printf "\nDone\n\n"

# --- 5) Polish (grammar/diacritics only, no structure change) ---
printf "\nRunning a final polish prompt...\n\n"
POLISH_PROMPT=$(cat <<'EOF'
Uprav následující český text: pouze oprav pravopis, diakritiku a sjednoť terminologii.
NEMĚŇ strukturu (názvy sekcí, počet odrážek) ani fakta. Vrať jen upravený text.

Text:
EOF
)
if [ "$VERBOSE" = 1 ]; then
  { printf '%s\n\n' "$POLISH_PROMPT"; cat "$WORK/merged.txt"; } \
    | ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} --verbose | tee "$OUTPUT_FILE" >/dev/null
else
  { printf '%s\n\n' "$POLISH_PROMPT"; cat "$WORK/merged.txt"; } \
    | ollama run "$MODEL" --think=false ${HIDE_THINK:+$HIDE_THINK} > "$OUTPUT_FILE"
fi
# CHANGE THEMES_MODEL TO MODEL, qwen is better for this task

printf '\nDone → %s\n' "$OUTPUT_FILE"

if [ -f "$OUTPUT_FILE" ]; then
  printf '\nThe text notes were successfully generated at: %s\n' "$OUTPUT_FILE"
  printf 'Script finished successfully, aborting.\n' >&2
  exit 0
else
  printf "\nSomething went wrong and the text notes were not generated.\n"
  printf "The script will now exit without generating the notes.\n"
  printf "Consider evaluating your choice of options and consulting with the README.md manual or an AI assistant.\n"
  printf 'Script failed generating an output file, aborting.\n' >&2
  exit 1
fi