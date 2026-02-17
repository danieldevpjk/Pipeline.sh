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
# This is a text-highlighting, Pipeline.sh, marker module
# It takes in a .txt text file and uses an ollama model (default is qwen3:8b-marker (custom settings variant, locally generated from qwen3:8b)) to highlight important phrases/words (like this: ***word***), without changing the original meaning of the text.
# This standalone module accepts only existing, standardized, pipeline.sh generated notes .txt files
# The user must enter 5 keywords (prompted for in interactive mode or entered upon running the script in non-interactive), which serve as the basis for the model, according to which it highlights important phrases.
# Keywords in notes about ecology could be for example: environment, renewable, solar, energy, ecology
# The keywords are LANGUAGE SPECIFIC! Input keywords based upon the language of the notes!
# The script supports only Czech for now

set -eu

# INPUT VARIABLES
# All input variables below work only if --interactive (-i) isn't on!
INPUT_FILE=""
MODEL="qwen3:8b-marker" # Only if --custom-model option is enabled, defaults to qwen3:8b-marker if input variables are off
OUTPUT_FILE=""
HEADING1=""
HEADING2=""
KEYWORD1=""
KEYWORD2=""
KEYWORD3=""
KEYWORD4=""
KEYWORD5=""

# OPTIONS --
# WARNING: some options (mainly --non-create and --custom-model options) might break the script!
# If your script fails to run due to ollama issues, consider running the script without these options enabled.
CHUNK_BYTES=10000 # --chunk-bytes, -b
NONCREATE=0 # --non-create, -n, doesn't create the default qwen3:8b-marker module variant, MUST be paired with --custom-model option.
INTERACTIVE=0 # --interactive, -i, turns off input variables and prompts the user through the entire script, great for beginners.
CUSTOM_MODEL=0 # --custom-model, -c, makes the user supply a MODEL input variable if -i is off, or prompts the user for a custom model if -i is on (NOTE: IT MUST BE A REASONING MODE THAT SUPPORTS --think=true OLLAMA OPTION!).
VISIBLE_THINK=0 # --visible-think, -t, removes the --hidethinking flag and makes the model paste its entire thought process into the OUTPUT_FILE, great for prompt debugging.
NO_HEADING=0 # --no-heading, -l, remove the requierments for headings to be included.

# Help function
usage() {
  cat <<EOF
Usage: ./keyword_marker_module.sh [options] [--] [INPUT_FILE] [MODEL] [OUTPUT_FILE] [HEADING1] [HEADING2] [KEYWORD1] [KEYWORD2] [KEYWORD3] [KEYWORD4] [KEYWORD5]

Options:

  -h, --help                Show this help and exit
  -v, --version             Show the current Pipeline.sh version
  -n, --non-create          Skip qwen3:8b-marker ollama model generation, must be paired with -c and a custom model (NOT RECOMMENDED)
  -i, --interactive         Run the script in interactive mode, bypassing the need for initial arguments
  -c, --custom-model        Make the user supply a custom MODEL input variable if -i is off, or prompts the user for a custom model if -i is on
                            (NOTE: IT MUST BE A REASONING MODE THAT SUPPORTS --think=true OLLAMA OPTION! NOT RECOMMENDED)

  -b N, --chunk-bytes=N     Select the size of the split chunks in bytes, which are later composed into the final notes (DEFAULT=10000)
  -t, --visible-think       Remove the --hidethinking flag and makes the model paste its entire thought process into the OUTPUT_FILE, great for prompt debugging
  -l, --no-heading          Remove the requirement for headings to be included.

Example usage: ./keyword_marker_module.sh --visible-think --chunk-bytes=10000 -- /home/user/Pipeline.sh/bare_notes/notes_ecology_before.txt /home/user/Pipeline.sh/marked_notes/notes_ecology_after.txt Ecology1 Lecture3 ecology renewable solar wind environment
NOTE: Do not include a model in between INPUT_FILE and OUTPUT_FILE, unless you supplied the --custom-model option!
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
    -n|--non-create) NONCREATE=1; shift ;;
    -i|--interactive)  INTERACTIVE=1; shift ;;
    -c|--custom-model) CUSTOM_MODEL=1; shift ;;
    -t|--visible-think) VISIBLE_THINK=1; shift ;;
    -l|--no-heading) NO_HEADING=1; shift ;;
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
    if [ "$CUSTOM_MODEL" -eq 1 ]; then
        if [ "$NO_HEADING" -eq 1 ]; then
            INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
            MODEL="${1:-$MODEL}";                 [ $# -gt 0 ] && shift || true
            OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
            KEYWORD1="${1:-$KEYWORD1}";           [ $# -gt 0 ] && shift || true
            KEYWORD2="${1:-$KEYWORD2}";           [ $# -gt 0 ] && shift || true
            KEYWORD3="${1:-$KEYWORD3}";           [ $# -gt 0 ] && shift || true
            KEYWORD4="${1:-$KEYWORD4}";           [ $# -gt 0 ] && shift || true
            KEYWORD5="${1:-$KEYWORD5}";           [ $# -gt 0 ] && shift || true
        else
            INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
            MODEL="${1:-$MODEL}";                 [ $# -gt 0 ] && shift || true
            OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
            HEADING1="${1:-$HEADING1}";           [ $# -gt 0 ] && shift || true
            HEADING2="${1:-$HEADING2}";           [ $# -gt 0 ] && shift || true
            KEYWORD1="${1:-$KEYWORD1}";           [ $# -gt 0 ] && shift || true
            KEYWORD2="${1:-$KEYWORD2}";           [ $# -gt 0 ] && shift || true
            KEYWORD3="${1:-$KEYWORD3}";           [ $# -gt 0 ] && shift || true
            KEYWORD4="${1:-$KEYWORD4}";           [ $# -gt 0 ] && shift || true
            KEYWORD5="${1:-$KEYWORD5}";           [ $# -gt 0 ] && shift || true
        fi
    else
        if [ "$NO_HEADING" -eq 1 ]; then
            INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
            OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
            KEYWORD1="${1:-$KEYWORD1}";           [ $# -gt 0 ] && shift || true
            KEYWORD2="${1:-$KEYWORD2}";           [ $# -gt 0 ] && shift || true
            KEYWORD3="${1:-$KEYWORD3}";           [ $# -gt 0 ] && shift || true
            KEYWORD4="${1:-$KEYWORD4}";           [ $# -gt 0 ] && shift || true
            KEYWORD5="${1:-$KEYWORD5}";           [ $# -gt 0 ] && shift || true
        else
            INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
            OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
            HEADING1="${1:-$HEADING1}";           [ $# -gt 0 ] && shift || true
            HEADING2="${1:-$HEADING2}";           [ $# -gt 0 ] && shift || true
            KEYWORD1="${1:-$KEYWORD1}";           [ $# -gt 0 ] && shift || true
            KEYWORD2="${1:-$KEYWORD2}";           [ $# -gt 0 ] && shift || true
            KEYWORD3="${1:-$KEYWORD3}";           [ $# -gt 0 ] && shift || true
            KEYWORD4="${1:-$KEYWORD4}";           [ $# -gt 0 ] && shift || true
            KEYWORD5="${1:-$KEYWORD5}";           [ $# -gt 0 ] && shift || true
        fi
    fi
fi

# Validate if input file, output file, model and keywords were included in non-interactive mode
if [ "$INTERACTIVE" -eq 0 ]; then
    if [ "$NO_HEADING" -eq 0 ]; then
        [ -n "$INPUT_FILE" ] && [ -f "$INPUT_FILE" ] && [ -n "$MODEL" ] && [ -n "$OUTPUT_FILE" ] && [ -n "$HEADING1" ] && [ -n "$HEADING2" ] && [ -n "$KEYWORD1" ] && [ -n "$KEYWORD2" ] && [ -n "$KEYWORD3" ] && [ -n "$KEYWORD4" ] && [ -n "$KEYWORD5" ] || { usage; exit 1; }
    else
        [ -n "$INPUT_FILE" ] && [ -f "$INPUT_FILE" ] && [ -n "$MODEL" ] && [ -n "$OUTPUT_FILE" ] && [ -n "$KEYWORD1" ] && [ -n "$KEYWORD2" ] && [ -n "$KEYWORD3" ] && [ -n "$KEYWORD4" ] && [ -n "$KEYWORD5" ] || { usage; exit 1; }
    fi
fi

# Create qwen3:8b-marker variant, if it doesn't already exist
if [ "$NONCREATE" -eq 0 ]; then
    printf "Checking if the default qwen3:8b-marker model exists...\n"
    if ollama list | grep -q -- qwen3:8b-marker; then
        printf "Default model variant already exists, skipping...\n\n"
    else
        printf "Default model variant doesn't exist, creating a qwen3:8b-marker variant...\n"
        printf "Pulling qwen3:8b...\n\n"
        ollama pull qwen3:8b
        if ollama list | grep -q -- qwen3:8b; then
            printf "\nSuccessfully pulled qwen3:8b.\n"
        else
            printf "\nError, failed to pull qwen3:8b, please install qwen3:8b manually through ollama and then run the script again.\n\n"
            printf 'Aborting.\n' >&2
            exit 1
        fi
        PREVDIR="$PWD"
        cd ..
        mkdir -p ollama_modelfiles
        cat > "$PWD/ollama_modelfiles/qwen3_8b_KeywordMarkerConf.Modelfile" <<'EOF'
FROM qwen3:8b

# Parameters
PARAMETER temperature 0
PARAMETER top_p 0.9
PARAMETER top_k 40
PARAMETER repeat_penalty 1.15
PARAMETER repeat_last_n 256
PARAMETER num_ctx 8192
PARAMETER seed 1234

EOF
        QWENMARKER_FILE="$PWD/ollama_modelfiles/qwen3_8b_KeywordMarkerConf.Modelfile"
        ollama create qwen3:8b-marker -f "$QWENMARKER_FILE"
        cd "$PREVDIR"
        if ollama list | grep -q -- qwen3:8b-marker; then
            printf "\nqwen3:8b-marker model variant created successfully.\n\n"
        else
            printf "\nqwen3:8b-marker model variant generation failed for some reason...\n"
            printf "Please, check with the manual or the software author for advice.\n"
            printf "Press enter to exit: \n"
            read -r yn
            printf 'Aborting.\n' >&2
            exit 1
        fi
    fi
elif [ "$NONCREATE" -eq 1 ] && [ "$CUSTOM_MODEL" -eq 0 ]; then
    if ! ollama list | grep -q -- qwen3:8b-marker; then
        printf "You have selected the --non-create (-n) option without the --custom-model (-c) option when running the script.\n"
        printf "This would be fine if the qwen3:8b-marker model already existed, however it doesn't, so the script will fail.\n"
        printf "Please run the --non-create (-n) option with the --custom-model (-c) option and supply your own model, or run the script without the --non-create option to create the qwen3:8b-marker model.\n"
        printf '\nAborting.\n' >&2
        exit 1
    fi
fi


if [ "$INTERACTIVE" -eq 1 ]; then
    clear
    printf "Hello, you have chosen to run keyword_marker_module.sh in interactive mode.\n"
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
                printf '\nYou have successfully selected an existing ollama model: %s\n\n' "$MODEL"
                break
            else
                printf '\nThe ollama model you have selected (%s), doesn'\''t exist on this device.\n' "$MODEL"
                printf "Do you wish to select a new model (Y/y)? Or continue with the default (N/n)? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    printf "Reloading model-select prompt...\n"
                    ;;
                    *)
                    printf "Proceeding with the default model (qwen3:8b-marker)...\n\n"
                    MODEL="qwen3:8b-marker"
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
        printf "\nYou will now be prompted to type 5 keywords, which are the main defining themes of your notes/transcript (for example, if the transcript is an integration math lecture, you could type: integral, function, mathematics, algebra, Riemann).\n"
        printf "These keywords will then be used to mark similar phrases or words in the notes, creating a highlight of important terms for better readability.\n"
        printf "We recommend you read the notes, which you wish to translate and think of important keywords for them, however you can also create keywords from the entire lecture.\n\n"
        printf "NOTE: These keywords are LANGUAGE SPECIFIC, if your text is in english, type an english keyword, if in czech, type a czech keyword.\n\n"

        printf "Type the first keyword: \n"
        read -r KEYWORD1
        printf "\nType the second keyword: \n"
        read -r KEYWORD2
        printf "\nType the third keyword: \n"
        read -r KEYWORD3
        printf "\nType the fourth keyword: \n"
        read -r KEYWORD4
        printf "\nType the fifth keyword: \n\n"
        read -r KEYWORD5

        printf "Your keywords have been saved.\n"
        printf 'Here are the keywords you have chosen: %s, %s, %s, %s, %s.\n' "$KEYWORD1" "$KEYWORD2" "$KEYWORD3" "$KEYWORD4" "$KEYWORD5"
        printf "Are these keywords correct? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*)
            break
            ;;
            *)
            printf "Reloading keyword selector...\n"
            sleep 5
            ;;
        esac
        clear
    done
    clear

    if [ "$NO_HEADING" -ne 1 ]; then
        while :; do
            printf "\nYou will now be prompted to enter the main heading (H1) and a secondary heading (H2) for your notes.\n"
            printf "These headings will then be included in the marked notes themselves, with H1 being the main title (for example, the course you're in, like Mathematics1) and H2 being the secondary title (like the title of a lesson, for example: Derivatives).\n"
            printf "NOTE: If you don't want to include any headings, please re-run the script with the option --no-heading (-l).\n\n"

            printf "Please, type the first heading (H1): \n"
            read -r HEADING1
            printf "\nNow type the second heading (H2): \n"
            read -r HEADING2

            printf "Your headings have been saved.\n"
            printf 'Here are the headings you have chosen: H1 = %s, H2 = %s.\n' "$HEADING1" "$HEADING2"
            printf "Are these headings correct? [y/N]\n"
            read -r yn
            case "$yn" in
                [Yy]*)
                break
                ;;
                *)
                printf "Reloading heading selector...\n"
                sleep 5
                ;;
            esac
            clear
        done
        clear
    fi

    while :;do
        printf "You are now going to be asked to enter the full path to the input notes file and the output, marked notes file...\n\n"

        while :; do
            printf "First, please enter the full path to the notes file, which you want to mark (with extension, no spaces; for example: /home/user/notes/notes-2.txt): \n"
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

        printf "You will now enter the path to the directory, where you want to save the output notes of this script and a name for the notes.\n\n"

        while :; do
            printf 'Enter full path to the directory where you want to save the marked notes:\n'
            read -r MARKEDDIR
            if [ ! -d "$MARKEDDIR" ]; then
                printf 'Directory does not exist—create it? [y/N]\n'
                read -r yn
                case "$yn" in
                    [Yy]*)
                    mkdir -p "$MARKEDDIR"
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

        printf '\nEnter a name for the marked notes file (no extension and no spaces):\n> '
        read -r MARKEDNAME

        OUTPUT_FILE="$MARKEDDIR/${MARKEDNAME}.txt"
        printf '\nYour marked notes will be saved as: %s.\n' "$OUTPUT_FILE"
        printf "\nDo you wish to proceed with your choice? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*)
            printf "\nSaving your choice...\n"
            mkdir -p "$MARKEDDIR"
            sleep 3
            break
            ;;
            *)
            clear
            ;;
        esac
    done

fi

printf "\nCreating chunking logic...\n\n"
sleep 3

# Workspace + chunking
export LANG="${LANG:-cs_CZ.UTF-8}"
export LC_ALL="${LC_ALL:-cs_CZ.UTF-8}"

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT INT HUP TERM
CHUNKDIR="$WORK/chunks"; mkdir -p "$CHUNKDIR"

# Prefer GNU split (-C does not split inside a line). Fallback to awk that also keeps whole lines.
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

# Start fresh output
: > "$OUTPUT_FILE"

# We’ll print headings only once (first chunk), then just append highlighted text.
WROTE_HEADINGS=0
n=0
for c in "$CHUNKDIR"/chunk_*.part; do
  n=$((n+1))
  CONTENT=$(cat "$c")

  if [ "$NO_HEADING" -ne 1 ] && [ "$WROTE_HEADINGS" -eq 0 ]; then
    BODY_CONTENT=$(cat <<EOF_BODY
# $HEADING1

## $HEADING2

$CONTENT
EOF_BODY
)
    WROTE_HEADINGS=1
  else
    BODY_CONTENT="$CONTENT"
  fi

    printf "\nRunning ollama model...\n\n"
    sleep 3

    PROMPT=$(cat <<EOF
ÚKOL
Jsi „zvýrazňovač pojmů“. Vrať PŘESNĚ stejný text, pouze některé výrazy obklopíš třemi hvězdičkami: ***výraz***

TÉMATICKÝ OKRUH (kotvy)
Pracuj s pěti kotvami {$KEYWORD1, $KEYWORD2, $KEYWORD3, $KEYWORD4, $KEYWORD5}. V duchu z nich odvoď významovou oblast (tématický okruh). Zvýrazňuj i morfologické tvary a odvozeniny; zjevné překlepy chápej sémanticky (text ale NEMĚŇ).
Kromě tématických kotev, označ také klíčová slova, která souvisí s hlavním tématem textu. Sám identifikuj hlavní téma textu a sám označ slova, nebo slovní spojení, která považuješ za klíčová pro téma.

NEPORUŠITELNÁ PRAVIDLA
1) Vrať text 1:1. Nesmíš změnit jediný znak (písmena, diakritiku, mezery, řádky, interpunkci). Smíš pouze vkládat páry „***“ okolo vybraných výrazů.
2) Zvýrazňuj POUZE celé výrazy (1–4 slov). Nikdy nevkládej *** dovnitř slova. Nikdy NEZAHRNUJ interpunkci (,:;.!?)([]/„“).
3) U víceslovného pojmu vlož hvězdičky těsně před první a za poslední slovo; interpunkci ponech venku.
4) Pokud je výraz už uvnitř ***výraz***, ponech ho tak; nezanořuj další hvězdičky. Nezdvojuj označení.
5) Nezvýrazňuj vycpávková/funkční slova (a, i, se, že, které apod.), ani čistá čísla bez významu.
6) Zvýrazňuj i taková slova (nebo ještě lépe, slovní spojení), která jsou vzdáleně oborově příbuzná s jednou z kotev, nebo hlavním tématem textu, což jsou například taková slova/termíny, jimiž by se mohl zaobírat pracovník z oboru (kdy je oborem jedna z kotev nebo hlavní téma textu, které sám identifikuješ).
7) Označ VEŠKERÉ odborné, cizojazyčné, nebo klíčové: termíny, slovní spojení nebo slova (nemusí být spojeny s kotvami ani hlavním tématem textu).

MINIMUM NA VĚTU/ŘÁDEK (coverage)
– Pro KAŽDOU větu a pro KAŽDÝ řádek odrážky (začínající „- “) zvýrazni alespoň jeden ***výraz***.
– V nadpisech zvýrazni hlavní pojem (pokud souvisí s tematickým okruhem).

VÝBĚROVÉ HEURISTIKY (pořadí přednosti)
A) ***Kotvy-řízené výrazy***: vyber pojmy významově příbuzné alespoň jedné kotvě (synonyma, hyponyma, související technologie/procesy/nástroje/jednotky/standardy/instituce/názvy entit). Pokud je dostupná víceslovná kolokace (ADJ+NOUN, NOUN+NOUN v genitivu…), zvýrazni kolokaci jako celek, nikoli jen její část.
B) ***Klíčová terminologie*** textu (odborné termíny, akronymy, cizí slova) relevantní k tematickému okruhu.
C) ***Oborové zkratky*** : vyber zkratky spadající pod obor, o který se text alespoň z malé části zajímá, například matematické zkratky nebo zkratky z informatiky a medicíny
D) Pokud věta/řádek neobsahuje nic z A), B) ani C), VŽDY zvýrazni nejvýznamnější obsahové podstatné jméno nebo krátké sousloví dané věty/řádku.

KONSISTENCE
Jakmile nějaký výraz jednou zvýrazníš (stejná povrchová podoba; ignoruj pouze rozdíl ve velikosti písmen), ***zvýrazni jej stejně při VŠECH dalších výskytech v CELÉM textu***. Nepoužívej částečné shody uvnitř jiných slov.

VÝSTUP
Vrať POUZE původní text s vloženými ***výraz***; bez komentářů, seznamů nebo vysvětlivek.

Nyní zpracuj následující text:

"""
$BODY_CONTENT
"""
EOF
)

    printf "Chunk %d/%d…\n\n" "$n" "$CNT"

    if [ "$VISIBLE_THINK" -eq 1 ]; then
        ollama run "$MODEL" --think=true "$PROMPT" >> "$OUTPUT_FILE"
    else
        ollama run "$MODEL" --think=true --hidethinking "$PROMPT" >> "$OUTPUT_FILE"
    fi

    # ensure the file ends with exactly one newline before appending the next chunk
    if [ -s "$OUTPUT_FILE" ] && [ "$(tail -c1 "$OUTPUT_FILE" 2>/dev/null || printf x)" != $'\n' ]; then
        printf '\n' >> "$OUTPUT_FILE"
    fi

done

printf "\nAll chunks processed.\n"
printf "Finished running ollama model, checking the output file...\n\n"

if [ -f "$OUTPUT_FILE" ]; then
    printf 'Your marked output notes have been successfully generated at %s!\n' "$OUTPUT_FILE"
    printf "Be sure to visually check the file contents for coherence (for example using cat, less or notepad).\n\n"
    if [ "$VISIBLE_THINK" -eq 1 ]; then
        printf "(NOTE: you have the --visible-think (or -t) option enabled, meaning that the file will contain not only your notes, but also the model thought process. Be sure to clean your document before further use!)\n\n"
    fi
    printf 'Script finished successfully, aborting.\n' >&2
    exit 0
else
    printf "Something failed and your output notes were not generated.\n"
    printf "Please check any error messages or attempt running script without any options and using the default model.\n"
    printf "(NOTE: it's likely an ollama issue, check that your ollama instance is working correctly and that your model supports --think=true and is correctly installed.)\n"
    printf "Press enter to continue: \n"
    read -r yn
    printf 'Script failed generating an output file, aborting.\n' >&2
    exit 1
fi
