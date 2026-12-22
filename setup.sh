#!/usr/bin/env bash
# Install Julia and the Julia VS Code extension on a Linux machine, and set up
# sessions that work like RStudio.
# No sudo is needed: everything goes into your home directory.
#
# Usage:
#   ./setup.sh            # installs Julia $JULIA_VERSION (set below)
#   ./setup.sh 1.11       # installs Julia 1.11 instead (any juliaup channel works)
#   ./setup.sh --minimal  # only steps 1 to 3, also with a version
#
# What it does:
#   1. Installs juliaup into ~/.juliaup (if missing) and adds it to PATH in your
#      shell startup files. juliaup then installs Julia into ~/.julia/juliaup.
#   2. Installs the requested Julia version and makes it the default. The
#      `release` channel is always installed too, because the language server
#      of the VS Code extension uses it.
#   3. Installs the Julia VS Code extension (julialang.language-julia) with the
#      `code` command, or with the VS Code Remote-SSH server on this machine.
#   4. Sets up RStudio-like sessions: a block in ~/.julia/config/startup.jl that
#      finds the project of the current folder and offers to install its
#      packages, a shared library of everyday packages, and two VS Code settings.
#      Your own lines and settings are kept.
#
# You can run the script again at any time. setup.ps1 does the same on Windows.
set -euo pipefail

# The Julia version to install. A command-line argument overrides it. Use the
# same version in setup.ps1.
JULIA_VERSION="1.13.4"
EXTENSION="julialang.language-julia"

step() { printf '\n==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

CHANNEL="$JULIA_VERSION"
minimal=no
for arg in "$@"; do
  case "$arg" in
    --minimal) minimal=yes ;;
    -*) fail "unknown option '$arg' (the only option is --minimal)" ;;
    *) CHANNEL="$arg" ;;
  esac
done

[ "$(uname -s)" = Linux ] || fail "this script is for Linux (found $(uname -s))"

# 1. juliaup ----------------------------------------------------------------------
export PATH="$HOME/.juliaup/bin:$PATH"
fresh_juliaup=no
if command -v juliaup >/dev/null 2>&1; then
  step "juliaup is already installed ($(command -v juliaup))"
else
  step "Installing juliaup and Julia ($CHANNEL) into your home directory"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL https://install.julialang.org | sh -s -- --yes --default-channel "$CHANNEL"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- https://install.julialang.org | sh -s -- --yes --default-channel "$CHANNEL"
  else
    fail "curl or wget is required to download juliaup"
  fi
  command -v juliaup >/dev/null 2>&1 || fail "juliaup was not installed in ~/.juliaup/bin"
  fresh_juliaup=yes
fi

# 2. Julia ------------------------------------------------------------------------
# Compare the Channel column only: the Version column can hold the same number.
has_channel() {
  juliaup status 2>/dev/null | awk -v channel="$1" '
    { if ($1 == "*") $1 = $2 }
    $1 == channel { found = 1 }
    END { exit !found }'
}

if ! has_channel "$CHANNEL"; then
  step "Installing Julia channel $CHANNEL"
  juliaup add "$CHANNEL" || fail "could not install Julia channel '$CHANNEL'"
fi
juliaup default "$CHANNEL"

if ! has_channel release; then
  step "Installing the release channel (used by the VS Code language server)"
  juliaup add release || echo "Could not add the release channel. VS Code will offer to install it."
fi

# Only the `julia` command of juliaup understands +channel. Another Julia that comes
# first in PATH would ignore the version chosen here.
if ! julia "+$CHANNEL" --version 2>/dev/null; then
  fail "the 'julia' command ($(command -v julia || echo "not found")) does not start Julia $CHANNEL.
If it is not the one from juliaup, remove its folder from PATH and run this script again."
fi

# 3. VS Code extension ------------------------------------------------------------
# Prefer the `code` command (a VS Code terminal, or VS Code installed locally).
# Otherwise use the newest VS Code Remote-SSH server in ~/.vscode-server, which
# exists once you have connected to this machine with VS Code at least once.
find_vscode_cli() {
  if command -v code >/dev/null 2>&1; then
    command -v code
    return
  fi
  local servers
  servers=$(ls -1t \
    "$HOME"/.vscode-server/cli/servers/*/server/bin/code-server \
    "$HOME"/.vscode-server/bin/*/bin/code-server 2>/dev/null || true)
  printf '%s\n' "$servers" | head -n 1
}

step "Installing the Julia VS Code extension"
vscode_cli="$(find_vscode_cli)"
if [ -n "$vscode_cli" ]; then
  "$vscode_cli" --install-extension "$EXTENSION" --force \
    || echo "Could not install the extension. Install '$EXTENSION' from the Extensions view of VS Code."
else
  echo "VS Code was not found on this machine, so this step was skipped."
  echo "Connect to this machine with VS Code (Remote-SSH) and run this script again"
  echo "in a VS Code terminal, or install '$EXTENSION' from the Extensions view."
fi

# 4. RStudio-like sessions --------------------------------------------------------
if [ "$minimal" = no ]; then
  step "Setting up RStudio-like sessions (the first time takes a few minutes)"
  program="$(mktemp)"
  cat > "$program" <<'JULIA'
# This program is the same in setup.sh and setup.ps1. Change both together.
import Pkg, TOML

# The shared library: packages that every script can use without a project.
const PACKAGES = ["TidierData", "DataFrames", "CSV", "Arrow", "Chain", "Dates",
                  "DBInterface", "BenchmarkTools", "Revise"]

# VS Code settings: show the code that runs, and its results, in the console.
const SETTINGS = ["julia.execution.codeInREPL" => "true",
                  "julia.execution.resultType" => "\"REPL\""]

const BLOCK_START = "# >>> RStudio-like sessions (added by the setup script) >>>"
const BLOCK_END = "# <<< RStudio-like sessions <<<"
const BLOCK = raw"""
# Running the setup script again rewrites this block, so keep your own lines
# outside it. To turn these features off, delete the block.

# Packages in the shared environment "@main" work in every session. Unlike the
# default environment, "@main" is not tied to one Julia version.
"@main" in LOAD_PATH || push!(LOAD_PATH, "@main")

# Use the project in this folder (or a parent folder), and offer to install the
# packages that it lists. An environment chosen with --project is kept.
try
    let project = Base.active_project(), found = Base.current_project()
        default = ["environments", "v$(VERSION.major).$(VERSION.minor)"]
        is_default = project === nothing || last(splitpath(dirname(project)), 2) == default
        if is_default && found !== nothing
            Base.set_active_project(found)
            isinteractive() && println(stderr, "Using the project ", found)
            project, is_default = found, false
        end

        # Look only in the project itself. Otherwise a package that is missing
        # here could be hidden by another version of it in "@main".
        absent = String[]
        if !is_default && isfile(project)
            load_path = copy(LOAD_PATH)
            try
                copy!(LOAD_PATH, ["@", "@stdlib"])
                names = keys(get(Base.parsed_toml(project), "deps", Dict{String,Any}()))
                append!(absent, sort!([n for n in names if Base.find_package(n) === nothing]))
            finally
                copy!(LOAD_PATH, load_path)
            end
        end

        # Commands given with -e stay silent: they are often Pkg commands.
        if !isempty(absent) && (isinteractive() || !isempty(PROGRAM_FILE))
            # Pkg.instantiate() fails if Manifest.toml does not have a package that
            # was added to Project.toml. Pkg.resolve() adds it to Manifest.toml.
            manifest = Base.project_file_manifest_path(project)
            listed = manifest === nothing ? absent : keys(Base.get_deps(Base.parsed_toml(manifest)))
            install = issubset(absent, listed) ? "Pkg.instantiate()" : "Pkg.resolve(); Pkg.instantiate()"
            println(stderr, "These packages of the project are not installed: ", join(absent, ", "))
            answer = "no"
            if stdin isa Base.TTY
                print(stderr, "Install them now? This can run code from the project's packages. [Y/n] ")
                answer = readline(stdin; keep = true)  # "" is Ctrl+D, "\n" is Enter
            end
            if !isempty(answer) && lowercase(strip(answer)) in ("", "y", "yes")
                Core.eval(Module(), Meta.parseall("import Pkg; " * install))
            else
                println(stderr, "Continuing without them. Code that uses them fails until you install them. Run:")
                println(stderr, "    julia --project=", '"', dirname(project), '"', " -e ", '"', "using Pkg; ", install, '"')
            end
        end
    end
catch err
    # A failed installation must not stop the session.
    if err isa InterruptException
        println(stderr, "\nContinuing without the packages of the project.")
    else
        printstyled(stderr, "The packages of the project were not installed:\n"; color = :yellow)
        println(stderr, sprint((io, e) -> Base.invokelatest(showerror, io, e), err))
        println(stderr, "If Manifest.toml comes from another Julia version, `using Pkg; Pkg.update()` can help.")
    end
end
"""

# Write `text` with the line ends that the file already uses.
newline_of(text) = occursin("\r\n", text) ? "\r\n" : "\n"

function add_startup_block()
    file = joinpath(first(DEPOT_PATH), "config", "startup.jl")
    old = isfile(file) ? read(file, String) : ""
    nl = newline_of(old)
    block = replace(string(BLOCK_START, "\n", BLOCK, BLOCK_END), "\n" => nl)
    from, to = findfirst(BLOCK_START, old), findfirst(BLOCK_END, old)
    if from === nothing && to === nothing
        gap = isempty(old) ? "" : endswith(old, "\n") ? nl : nl * nl
        new = string(old, gap, block, nl)
    elseif from !== nothing && to !== nothing && first(from) < first(to)
        new = string(old[1:prevind(old, first(from))], block, old[nextind(old, last(to)):end])
    else
        error("$file has only one of the two marker lines of the block. Delete what is left of the block and run this script again.")
    end
    if new == old
        println("Startup file: already set up ($file)")
    else
        mkpath(dirname(file))
        write(file, new)
        println("Startup file: updated $file")
    end
end

# The top-level keys of a JSON file with comments, and the position of its first
# "{". Returns nothing if the text is not one complete object.
function scan_settings(text)
    token = r"//[^\n]*|/\*.*?\*/|\"(?:[^\"\\]++|\\.)*+\"|[{}\[\]:]|[^\s{}\[\]:\"/]+|."s
    found, start, depth, previous = String[], 0, 0, ""
    for m in eachmatch(token, text)
        t = m.match
        (startswith(t, "//") || startswith(t, "/*") || all(isspace, t) || t == "\ufeff") && continue
        t == "\"" && return nothing  # a string without an end
        if start == 0
            t == "{" || return nothing
            start = m.offset
        elseif depth == 0
            return nothing
        end
        t in ("{", "[") && (depth += 1)
        t in ("}", "]") && (depth -= 1)
        t == ":" && depth == 1 && push!(found, strip(previous, '"'))
        previous = t
    end
    return start > 0 && depth == 0 ? (found, start) : nothing
end

function add_settings(file)
    text = isfile(file) ? read(file, String) : ""
    isempty(strip(text)) && (text = "{\n}\n")
    scan = scan_settings(text)
    scan === nothing && error("$file is not a valid settings file")
    found, start = scan
    new = ["    \"$key\": $value" for (key, value) in SETTINGS if !(key in found)]
    isempty(new) && return println("VS Code settings: already set, nothing changed ($file)")
    nl = newline_of(text)
    rest = text[nextind(text, start):end]
    after = string(isempty(found) ? "" : ",", occursin(r"^[ \t]*\r?\n", rest) ? "" : nl)
    mkpath(dirname(file))
    write(file, string(text[1:start], nl, join(new, "," * nl), after, rest))
    println("VS Code settings: updated $file")
end

function add_all_settings()
    config = Sys.iswindows() ? ENV["APPDATA"] : get(ENV, "XDG_CONFIG_HOME", joinpath(homedir(), ".config"))
    # The first is for connections to this computer (Remote-SSH), the second is
    # for VS Code that runs on this computer.
    places = [joinpath(homedir(), ".vscode-server") => joinpath("data", "Machine"),
              joinpath(config, "Code") => "User"]
    files = [joinpath(root, folder, "settings.json") for (root, folder) in places if isdir(root)]
    isempty(files) && println("VS Code settings: skipped, because VS Code was not used on this computer yet.\n",
                              "Open VS Code once and run this script again.")
    foreach(add_settings, files)
end

function add_packages()
    Pkg.activate("main"; shared = true)
    manifest = joinpath(dirname(Pkg.project().path), "Manifest.toml")
    made_with = isfile(manifest) ? get(TOML.parsefile(manifest), "julia_version", nothing) : nothing
    new = setdiff(PACKAGES, keys(Pkg.project().dependencies))
    if !isempty(new)
        # Choose all versions anew. By default, Pkg keeps the versions that are
        # already here, and can then pick a very old version of a new package.
        Pkg.add(new; preserve = Pkg.PRESERVE_NONE)
    elseif made_with !== nothing && Base.thisminor(VersionNumber(made_with)) != Base.thisminor(VERSION)
        println("The shared library was made with Julia $made_with. Updating it.")
        Pkg.update()
    else
        Pkg.instantiate()
    end
    println("Shared library: ", join(PACKAGES, ", "))
end

# Do all steps, also if one of them fails.
failed = false
for step in (add_startup_block, add_all_settings, add_packages)
    try
        step()
    catch err
        global failed = true
        println(stderr, "warning: ", sprint(showerror, err))
    end
end
exit(failed ? 1 : 0)
JULIA
  # Without /dev/null, Julia could read the rest of this script from a pipe.
  julia "+$CHANNEL" --startup-file=no "$program" </dev/null \
    || echo "This step is not complete (see the warnings above). Run this script again to retry."
  rm -f "$program"
fi

# Summary -------------------------------------------------------------------------
step "Done"
juliaup status
echo
if [ "$fresh_juliaup" = yes ]; then
  echo "juliaup added itself to PATH in your shell startup files. Open a new terminal,"
  echo "or run this in the current one:"
  echo "    export PATH=\"\$HOME/.juliaup/bin:\$PATH\""
fi
echo "If VS Code is connected to this machine, reload the window"
echo "(Developer: Reload Window) so the extension finds Julia."

# Julia is installed in the home directory, so the setup files are no longer
# needed. Do not print a command that deletes the folder: it can also hold other
# files (for example ~/Downloads). There is no folder when the script comes from a
# pipe.
if [ -f "${BASH_SOURCE[0]:-}" ]; then
  echo
  echo "Julia does not need the setup files (setup.sh, setup.ps1, Instructions.md)."
  echo "You can delete them from this folder:"
  echo "    $(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
