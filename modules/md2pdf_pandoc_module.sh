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
# This is a text-to-pdf, Pipeline.sh, post-processing module
# It takes in a Pipeline.sh generated, .txt text notes file and uses pandoc to translate the embedded markdown in the notes into LaTeX, generates a TeX header and renders it into a pdf.
# This standalone module accepts only existing, standardized, pipeline.sh generated notes .txt files (generated using pipeline.sh, keyword_marker_module.sh or qwen_instruct_summarize.sh modules).
# User can configure the output pdf styling (such as: Bold/Italic headings, text color, fonts, text size etc.) by editing the ~/Pipeline.sh/config/post-processor.conf config file included in the main Pipeline.sh project file.
# We recommend that users consult the README.md manual in the main project folder for more information.
# NOTE: for now, the script is only able to process Czech text. English will be comming in the future

set -eu

# Locate default config function
getdefconf() {
    PREVDIR="$PWD"
    cd ..
    cd config
    DEFCONFDIR="$PWD"
    CONF="$DEFCONFDIR/post-processor.conf"
    cd "$PREVDIR"
}
# End function

# INPUT VARIABLES
# All input variables below work only if --interactive (-i) isn't on!
getdefconf # Calls a function which sets the CONF input variable as the default config, if none is supplied
INPUT_FILE=""
OUTPUT_FILE=""

# OPTIONS --
CUSTOM_CONFIG=0 # --custom-config, -c, makes the user supply a CONF input variable if -i is off, or prompts the user for a custom config if -i is on (NOTE: THE CONFIG MUST BE COMPATIBLE WITH THIS SCRIPT AND END WITH .conf!).
INTERACTIVE=0 # --interactive, -i, turns off input variables and prompts the user through the entire script, great for beginners.
DEBUG=0 # --debug, -d, turns on debug, which prints out the first 200 lines of Pandoc's LaTeX (with your header) during pdf generation

# Help function
usage() {
  cat <<EOF
WARNING: This script works reliably EXCLUSIVELY with Pipeline.sh (or it's submodules) generated notes, for further information, please consult README.md

Usage: ./md2pdf_pandoc_module.sh [options] [--] [CONF] [INPUT_FILE] [OUTPUT_FILE]

  -h, --help           Show this help and exit
  -v, --version        Show the current Pipeline.sh version
  -i, --interactive    Runs the script in interactive mode, bypassing the need for initial arguments
  -d, --debug          Turns on debug, which prints out the first 200 lines of Pandoc's LaTeX (with your header) during pdf generation
  -c, --custom-config  Makes the user supply a CONF input variable if -i is off, or prompts the user for a custom config if -i is on
                       (NOTE: THE CONFIG MUST BE COMPATIBLE WITH THIS SCRIPT AND END WITH .conf!)


Example usage: ./md2pdf_pandoc_module.sh --debug --custom-config -- /home/user/Custom_configs/custom_post-processor.conf /home/user/Pipeline.sh/notes/marked_notes_ecology.txt /home/user/Pipeline.sh/pdf_notes/notes_ecology_rendered.pdf
NOTE: Include the custom config file ONLY IF you didn't include the -i option and if you have enabled the --custom-config option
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
    -i|--interactive)  INTERACTIVE=1; shift ;;
    -d|--debug) DEBUG=1; shift ;;
    -c|--custom-config) CUSTOM_CONFIG=1; shift ;;
    --) shift; break ;;                # end of options
    -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
    *)  break ;;                       # first positional
  esac
done

if [ "$INTERACTIVE" -eq 0 ]; then
    if [ "$CUSTOM_CONFIG" -eq 1 ]; then
        CONF="${1:-$CONF}";                   [ $# -gt 0 ] && shift || true
        INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
    else
        INPUT_FILE="${1:-$INPUT_FILE}";       [ $# -gt 0 ] && shift || true
        OUTPUT_FILE="${1:-$OUTPUT_FILE}";     [ $# -gt 0 ] && shift || true
    fi
fi

# Validate if input file, output file and custom config (if custom config wasn't included, it will still pass, because CONF is set to default config at launch) were included in non-interactive mode
if [ "$INTERACTIVE" -eq 0 ]; then
    [ -n "$INPUT_FILE" ] && [ -f "$INPUT_FILE" ] && [ -n "$CONF" ] && [ -n "$OUTPUT_FILE" ] || { usage; exit 1; }
fi

if [ "$INTERACTIVE" -eq 1 ]; then
    clear
    printf "Hello, you have chosen to run md2pdf_pandoc_module.sh in interactive mode.\n"
    printf "Text prompts will guide you through the entire script.\n\n"
    printf "Press enter to continue: \n"
    read -r yn

    while :; do
        if [ "$CUSTOM_CONFIG" -eq 1 ]; then
            printf "\nYou have selected the --custom-config (-c) option when running the script.\n\n"
            printf "WARNING: your custom config file MUST follow the standards used by this script and if you have created ANY custom options, you MUST also add your options into THIS script.\n"
            printf "(NOTE: if you only moved the default config file to a new location without adding any new options, you can safely ignore this warning.)\n\n"
            printf "Please enter the full path to your custom config file (full path with extension (.conf), no spaces): \n"
            read -r CONF
            # Check if the model exists
            if [ -f "$CONF" ]; then
                printf '\nYou have successfully selected an existing config file: %s\n' "$CONF"
                printf "Do you wish to continue with your choice? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    break
                    ;;
                    *)
                    printf "\n\nReloading config selector...\n"
                    sleep 3
                    ;;
                esac
            else
                printf '\nThe config file you have selected (%s), doesn'\''t exist on this device.\n' "$CONF"
                printf "Do you wish to select a new config file (Y/y)? Or continue with the default (N/n)? [y/N]\n"
                read -r yn
                case "$yn" in
                    [Yy]*)
                    printf "\n\nReloading config selector...\n"
                    sleep 3
                    ;;
                    *)
                    getdefconf
                    printf '\n\nProceeding with the default config file (%s)...\n' "$CONF"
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
        printf "\nYou are now going to be asked to enter the full path to the input notes file and the output, pdf notes file...\n\n"

        while :; do
            printf "First, please enter full path to the text notes file, which you want to translate to pdf (with extension, no spaces; for example: /home/user/notes/notes-2.txt): \n"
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

        printf "You will now enter the full path to the directory, where you want to save the output pdf notes of this script and a name for the pdf file.\n\n"

        while :; do
            PDFDIR=""
            printf 'Enter full path to the directory where you want to save the pdf notes:\n'
            read -r PDFDIR
            if [ ! -d "$PDFDIR" ]; then
                printf 'Directory does not exist—create it? [y/N]\n'
                read -r yn
                case "$yn" in
                    [Yy]*)
                    mkdir -p "$PDFDIR"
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

        printf '\nEnter a name for the pdf notes file (no extension and no spaces):\n> '
        read -r PDFNAME

        OUTPUT_FILE="$PDFDIR/${PDFNAME}.pdf"
        printf '\nYour pdf notes will be saved as: %s.\n' "$OUTPUT_FILE"
        printf "\nDo you wish to proceed with your choice? [y/N]\n"
        read -r yn
        case "$yn" in
            [Yy]*)
            printf "\nSaving your choice...\n"
            mkdir -p "$PDFDIR"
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

printf "Assembling the TeX header...\n\n"
sleep 3

# Load config
# shellcheck disable=SC1090
. "$CONF"

# Defaults
MAIN_FONT="${MAIN_FONT:-DejaVu Sans}"

# --- Faces (bold/italic) built safely (no echo) ---
H1FACE=""
[ "${HEADING_1_BOLD}"   = "true" ] && H1FACE="${H1FACE}\\bfseries "
[ "${HEADING_1_ITALIC}" = "true" ] && H1FACE="${H1FACE}\\itshape "

H2FACE=""
[ "${HEADING_2_BOLD}"   = "true" ] && H2FACE="${H2FACE}\\bfseries "
[ "${HEADING_2_ITALIC}" = "true" ] && H2FACE="${H2FACE}\\itshape "

H3FACE=""
[ "${HEADING_3_BOLD}"   = "true" ] && H3FACE="${H3FACE}\\bfseries "
[ "${HEADING_3_ITALIC}" = "true" ] && H3FACE="${H3FACE}\\itshape "

case "${HEADING_1_POSITION}" in
  center) H1PLACE_DEF='\newcommand{\placeOne}[1]{\makebox[\textwidth][c]{#1}}' ;;
  right)  H1PLACE_DEF='\newcommand{\placeOne}[1]{\makebox[\textwidth][r]{#1}}' ;;
  *)      H1PLACE_DEF='\newcommand{\placeOne}[1]{#1}' ;;
esac
case "${HEADING_2_POSITION}" in
  center) H2PLACE_DEF='\newcommand{\placeTwo}[1]{\makebox[\textwidth][c]{#1}}' ;;
  right)  H2PLACE_DEF='\newcommand{\placeTwo}[1]{\makebox[\textwidth][r]{#1}}' ;;
  *)      H2PLACE_DEF='\newcommand{\placeTwo}[1]{#1}' ;;
esac
case "${HEADING_3_POSITION}" in
  center) H3PLACE_DEF='\newcommand{\placeThree}[1]{\makebox[\textwidth][c]{#1}}' ;;
  right)  H3PLACE_DEF='\newcommand{\placeThree}[1]{\makebox[\textwidth][r]{#1}}' ;;
  *)      H3PLACE_DEF='\newcommand{\placeThree}[1]{#1}' ;;
esac

# helper: strip leading '#'
hex() { printf "%s" "$1" | tr -d '#'; }

# compute baselines (≈ 1.2× line height)
base() { awk "BEGIN{printf \"%d\", $1*12/10}"; }

TMP="$(mktemp -d)"
if [ "$DEBUG" -eq 0 ]; then
  trap 'rm -rf "$TMP"' EXIT
else
  echo "DEBUG on — header at: $TMP/header.tex"
fi

cat > "$TMP/header.tex" <<EOF
% ---- Auto-generated from $CONF ----
\usepackage{xcolor}
\usepackage{titlesec}
\usepackage{pagecolor}
\usepackage{varwidth} % for pill-width boxes

% Colors
\definecolor{mainfg}{HTML}{$(hex "$MAIN_TEXT_FG_COLOR")}
\definecolor{mainbg}{HTML}{$(hex "$MAIN_TEXT_BG_COLOR")}
\definecolor{h1fg}{HTML}{$(hex "$HEADING_1_FG_COLOR")}
\definecolor{h1bg}{HTML}{$(hex "$HEADING_1_BG_COLOR")}
\definecolor{h2fg}{HTML}{$(hex "$HEADING_2_FG_COLOR")}
\definecolor{h2bg}{HTML}{$(hex "$HEADING_2_BG_COLOR")}
\definecolor{h3fg}{HTML}{$(hex "$HEADING_3_FG_COLOR")}
\definecolor{h3bg}{HTML}{$(hex "$HEADING_3_BG_COLOR")}
\definecolor{mspanfg}{HTML}{$(hex "$MARKED_PHRASE_FG_COLOR")}
\definecolor{mspanbg}{HTML}{$(hex "$MARKED_PHRASE_BG_COLOR")}

% Page & main text color
\pagecolor{mainbg}
\color{mainfg}

% --- Heading helpers (from shell vars) ---
\newcommand{\hOneFace}{$H1FACE}
\newcommand{\hTwoFace}{$H2FACE}
\newcommand{\hThreeFace}{$H3FACE}

% Placement macros (from config)
$H1PLACE_DEF
$H2PLACE_DEF
$H3PLACE_DEF

% Pill-width color boxes for headings
\newcommand{\hOneBox}[1]{\colorbox{h1bg}{\begin{varwidth}{\linewidth}#1\end{varwidth}}}
\newcommand{\hTwoBox}[1]{\colorbox{h2bg}{\begin{varwidth}{\linewidth}#1\end{varwidth}}}
\newcommand{\hThreeBox}[1]{\colorbox{h3bg}{\begin{varwidth}{\linewidth}#1\end{varwidth}}}

% Sizes
\newcommand{\hOneSize}{\fontsize{$HEADING_1_SIZE}{$(base "$HEADING_1_SIZE")}\selectfont}
\newcommand{\hTwoSize}{\fontsize{$HEADING_2_SIZE}{$(base "$HEADING_2_SIZE")}\selectfont}
\newcommand{\hThreeSize}{\fontsize{$HEADING_3_SIZE}{$(base "$HEADING_3_SIZE")}\selectfont}

% Marked-phrase macro from config (used by our preprocessor)
\newcommand{\markspan}[1]{%
  \colorbox{mspanbg}{%
    \textcolor{mspanfg}{\textbf{\emph{\fontsize{$MARKED_PHRASE_SIZE}{$(base "$MARKED_PHRASE_SIZE")}\selectfont #1}}}%
  }%
}

% *** Wrapper formatters (no '#' in \titleformat args) ***
\newcommand{\HOneFormat}[1]{\placeOne{\hOneBox{\hOneSize #1}}}
\newcommand{\HTwoFormat}[1]{\placeTwo{\hTwoBox{\hTwoSize #1}}}
\newcommand{\HThreeFormat}[1]{\placeThree{\hThreeBox{\hThreeSize #1}}}

% Apply after all packages; force block headings
\AtBeginDocument{%
  \titleformat{\section}[block]{\color{h1fg}\hOneFace}{}{0pt}{\HOneFormat}%
  \titleformat{\subsection}[block]{\color{h2fg}\hTwoFace}{}{0pt}{\HTwoFormat}%
  \titleformat{\subsubsection}[block]{\color{h3fg}\hThreeFace}{}{0pt}{\HThreeFormat}%
  \titlespacing*{\section}{0pt}{*1}{*0.8}%
  \titlespacing*{\subsection}{0pt}{*1}{*0.6}%
  \titlespacing*{\subsubsection}{0pt}{*1}{*0.6}%
}
EOF


if [ "$DEBUG" -eq 1 ]; then
  printf "\n\n=== BEGIN DEBUG ===\n\n"
  echo "=== First 200 lines of Pandoc's LaTeX (with your header) ==="
  pandoc -s --from=markdown+raw_tex -t latex "$INPUT_FILE" -H "$TMP/header.tex" \
  | nl -ba | sed -n '1,200p'
  echo "=== End LaTeX preview ==="
  printf "\n\n=== END DEBUG ===\n\n"
fi

# Convert ***marked*** -> \markspan{...} with TeX escaping
BODY="$TMP/body.md"
perl -CSDA -0777 -pe '
  sub texesc {
    my $s = shift;
    $s =~ s/\\/\\textbackslash{}/g;
    $s =~ s/([%#\$&_\{\}])/\\$1/g;
    $s =~ s/\^/\\^{} /g;
    $s =~ s/~/\\textasciitilde{}/g;
    return $s;
  }
  s/\*\*\*([^\*\n][^*]*?)\*\*\*/"\\markspan{".texesc($1)."}"/ge;
' "$INPUT_FILE" > "$BODY"
INPUT_FILE="$BODY"

printf "\nAssembling the pandoc command...\n\n"

# NOTE: to use 14pt body size reliably, use "extarticle" class.
# Build argv safely (quotes preserved)
set -- \
  -s \
  --from=markdown+raw_tex \
  --pdf-engine=xelatex \
  -V documentclass=extarticle \
  -V "fontsize=${MAIN_TEXT_SIZE}pt" \
  -V "mainfont=${MAIN_FONT:-DejaVu Sans}" \
  -V lang=cs \
  -V geometry:margin=20mm \
  -H "$TMP/header.tex"

# Run pandoc with those args
printf "Running pandoc...\n\n"
pandoc "$INPUT_FILE" -o "$OUTPUT_FILE" "$@"
echo "Wrote $OUTPUT_FILE"

# Check if OUTPUT_FILE was generated
if [ -f "$OUTPUT_FILE" ]; then
  printf '\nThe pdf notes were successfully generated at: %s\n' "$OUTPUT_FILE"
  printf 'Script finished successfully, aborting.\n' >&2
  exit 0
else
  printf "\nSomething went wrong and the pdf notes were not generated.\n"
  printf "The script will now exit without generating the pdf.\n"
  printf "Consider evaluating your choice of options and consulting with the README.md manual or an AI assistant.\n"
  printf 'Script failed generating an output file, aborting.\n' >&2
  exit 1
fi