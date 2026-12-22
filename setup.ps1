# Install Julia and the Julia VS Code extension on a Windows computer, and set
# up sessions that work like RStudio. No administrator rights are needed.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File setup.ps1            # Julia version set below
#   powershell -ExecutionPolicy Bypass -File setup.ps1 1.11       # another juliaup channel
#   powershell -ExecutionPolicy Bypass -File setup.ps1 -Minimal   # only steps 1 to 3
#
# What it does:
#   1. Installs juliaup from the Microsoft Store (if missing).
#   2. Installs the requested Julia version and makes it the default. The
#      `release` channel is always installed too, because the language server
#      of the VS Code extension uses it.
#   3. Installs the Julia VS Code extension (julialang.language-julia) with the
#      `code` command.
#   4. Sets up RStudio-like sessions: a block in startup.jl that finds the
#      project of the current folder and offers to install its packages, a shared
#      library of everyday packages, and two VS Code settings. Your own lines and
#      settings are kept.
#
# You can run the script again at any time. setup.sh does the same on Linux.
[CmdletBinding()]  # makes an unknown option an error
param(
    [switch]$Minimal,
    # The Julia version to install. Use the same version in setup.sh.
    [string]$Channel = '1.13.4'
)
$ErrorActionPreference = 'Stop'
$Extension = 'julialang.language-julia'

function Step([string]$Message) { Write-Host "`n==> $Message" }
function Test-Command([string]$Name) { [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

# 1. juliaup ----------------------------------------------------------------------
$freshJuliaup = $false
if (Test-Command juliaup) {
    Step "juliaup is already installed ($((Get-Command juliaup).Source))"
} else {
    Step 'Installing juliaup from the Microsoft Store'
    if (-not (Test-Command winget)) {
        throw 'winget is not available. Install Julia from https://julialang.org/install, then run this script again.'
    }
    winget install --name Julia --id 9NJNWW8PVKMN -e -s msstore --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) { throw 'winget could not install Julia' }
    # The Microsoft Store puts the `julia` and `juliaup` commands in this folder.
    $env:Path = "$env:LOCALAPPDATA\Microsoft\WindowsApps;$env:Path"
    if (-not (Test-Command juliaup)) {
        throw 'Julia is installed, but this terminal cannot find it. Open a new terminal and run this script again.'
    }
    $freshJuliaup = $true
}

# 2. Julia ------------------------------------------------------------------------
# Compare the Channel column only: the Version column can hold the same number.
function Test-Channel([string]$Name) {
    foreach ($line in (juliaup status)) {
        $words = @("$line".Trim() -split '\s+' | Where-Object { $_ -ne '*' })
        if ($words.Count -gt 0 -and $words[0] -eq $Name) { return $true }
    }
    return $false
}

if (-not (Test-Channel $Channel)) {
    Step "Installing Julia channel $Channel"
    juliaup add $Channel
    if ($LASTEXITCODE -ne 0) { throw "could not install Julia channel '$Channel'" }
}
juliaup default $Channel
if ($LASTEXITCODE -ne 0) { throw "could not make '$Channel' the default Julia channel" }

if (-not (Test-Channel 'release')) {
    Step 'Installing the release channel (used by the VS Code language server)'
    juliaup add release
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'Could not add the release channel. VS Code will offer to install it.'
    }
}

# Only the `julia` command of juliaup understands +channel. Another Julia that comes
# first in PATH would ignore the version chosen here.
function Test-Launcher {
    $ErrorActionPreference = 'Continue'  # error output of julia must not stop the script
    if (-not (Test-Command julia)) { return $false }
    $version = julia "+$Channel" --version 2>$null
    if ($LASTEXITCODE -ne 0) { return $false }
    Write-Host $version
    return $true
}

if (-not (Test-Launcher)) {
    $found = if (Test-Command julia) { (Get-Command julia).Source } else { 'not found' }
    throw @"
The 'julia' command ($found) does not start Julia $Channel.
1. In the Windows settings, search for 'App execution aliases' and turn on Julia.
2. If the path above is not in a WindowsApps folder, remove its folder from PATH
   ('Edit environment variables for your account').
Then open a new terminal and run this script again.
"@
}

# 3. VS Code extension ------------------------------------------------------------
Step 'Installing the Julia VS Code extension'
if (Test-Command code) {
    code --install-extension $Extension --force
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Could not install the extension. Install '$Extension' from the Extensions view of VS Code."
    }
} else {
    Write-Host "The 'code' command was not found, so this step was skipped."
    Write-Host "Install VS Code and run this script again, or install '$Extension'"
    Write-Host 'from the Extensions view.'
}

# 4. RStudio-like sessions --------------------------------------------------------
if (-not $Minimal) {
    Step 'Setting up RStudio-like sessions (the first time takes a few minutes)'
    $program = Join-Path ([IO.Path]::GetTempPath()) "julia-setup-$PID.jl"
    [IO.File]::WriteAllText($program, @'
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
'@)
    try {
        julia "+$Channel" --startup-file=no $program
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'This step is not complete (see the warnings above). Run this script again to retry.'
        }
    } finally {
        Remove-Item -LiteralPath $program -Force
    }
}

# Summary -------------------------------------------------------------------------
Step 'Done'
juliaup status
Write-Host ''
if ($freshJuliaup) { Write-Host "Open a new terminal before you use 'julia'." }
Write-Host 'If VS Code is open, reload the window (Developer: Reload Window) so the'
Write-Host 'extension finds Julia.'

# Julia is installed in the user profile, so the setup files are no longer needed.
# Do not print a command that deletes the folder: it can also hold other files (for
# example Downloads). There is no folder when the script comes from a pipe.
if ($PSScriptRoot) {
    Write-Host ''
    Write-Host 'Julia does not need the setup files (setup.sh, setup.ps1, Instructions.md).'
    Write-Host 'You can delete them from this folder:'
    Write-Host "    $PSScriptRoot"
}
