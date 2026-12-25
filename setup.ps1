# This script installs Julia and the Julia VS Code extension on a Windows
# computer. It also configures sessions that work like RStudio. You do not need
# administrator rights.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File setup.ps1            # the Julia version set below
#   powershell -ExecutionPolicy Bypass -File setup.ps1 1.11       # another juliaup channel
#   powershell -ExecutionPolicy Bypass -File setup.ps1 -Minimal   # only steps 1 to 3
#
# The script does these steps:
#   1. If juliaup is missing, install it from the Microsoft Store.
#   2. Install the requested Julia version and make it the default. Always install
#      the `release` channel too, because the language server of the VS Code
#      extension uses it.
#   3. Install the Julia VS Code extension (julialang.language-julia) with the
#      `code` command.
#   4. Configure RStudio-like sessions, and keep your own lines and settings:
#      - Add a block to startup.jl. The block finds the project of the current
#        folder and offers to install its packages.
#      - Install a shared library of everyday packages.
#      - Add two VS Code settings.
#
# You can run the script again at any time. setup.sh does the same on Linux.
[CmdletBinding()]  # an unknown option causes an error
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
        throw 'winget is not available. Install Julia from https://julialang.org/install. Then run this script again.'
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
# Compare only the Channel column, because the Version column can hold the same
# number.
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
    Step 'Installing the release channel (the VS Code language server uses it)'
    juliaup add release
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'The script could not add the release channel. VS Code will offer to install it.'
    }
}

# Only the `julia` command of juliaup understands +channel. If another Julia comes
# first in PATH, it ignores the version that this script selects.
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
The 'julia' command ($found) does not start Julia $Channel. Do these steps:
1. In the Windows settings, search for 'App execution aliases' and turn on Julia.
2. If the path above is not in a WindowsApps folder, remove its folder from PATH
   ('Edit environment variables for your account').
3. Open a new terminal and run this script again.
"@
}

# 3. VS Code extension ------------------------------------------------------------
Step 'Installing the Julia VS Code extension'
if (Test-Command code) {
    code --install-extension $Extension --force
    if ($LASTEXITCODE -ne 0) {
        Write-Host "The script could not install the extension. Install '$Extension' from the Extensions view of VS Code."
    }
} else {
    Write-Host "The script did not find the 'code' command, so it skipped this step."
    Write-Host 'To install the extension, do one of these:'
    Write-Host '  - Install VS Code. Then run this script again.'
    Write-Host "  - Install '$Extension' from the Extensions view of VS Code."
}

# 4. RStudio-like sessions --------------------------------------------------------
if (-not $Minimal) {
    Step 'Configuring RStudio-like sessions (the first time, this takes a few minutes)'
    $program = Join-Path ([IO.Path]::GetTempPath()) "julia-setup-$PID.jl"
    [IO.File]::WriteAllText($program, @'
# This program is the same in setup.sh and setup.ps1. If you change one copy,
# change the other copy too.
import Pkg, TOML

# The shared library. Every script can use these packages without a project.
const PACKAGES = ["TidierData", "DataFrames", "CSV", "Arrow", "Chain", "Dates",
                  "DBInterface", "BenchmarkTools", "Revise"]

# These VS Code settings show the code that runs, and its results, in the REPL.
const SETTINGS = ["julia.execution.codeInREPL" => "true",
                  "julia.execution.resultType" => "\"REPL\""]

const BLOCK_START = "# >>> RStudio-like sessions (added by the setup script) >>>"
const BLOCK_END = "# <<< RStudio-like sessions <<<"
const BLOCK = raw"""
# If you run the setup script again, it rewrites this block. Keep your own lines
# outside the block. To turn these features off, delete the block.

# Packages in the shared library (the "@main" environment) work in every session.
# The default environment belongs to one Julia version, but "@main" does not.
"@main" in LOAD_PATH || push!(LOAD_PATH, "@main")

# Use the project in this folder or in a parent folder. Offer to install the
# packages that the project lists. If --project selects an environment, keep it.
try
    let project = Base.active_project(), found = Base.current_project()
        default = ["environments", "v$(VERSION.major).$(VERSION.minor)"]
        is_default = project === nothing || last(splitpath(dirname(project)), 2) == default
        if is_default && found !== nothing
            Base.set_active_project(found)
            isinteractive() && println(stderr, "Using the project ", found)
            project, is_default = found, false
        end

        # Look only in the project itself. If a package is missing here, another
        # version of it in "@main" could hide the problem.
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

        # Print nothing for -e commands, because they are often Pkg commands.
        if !isempty(absent) && (isinteractive() || !isempty(PROGRAM_FILE))
            # If Project.toml has a new package that is not in Manifest.toml,
            # Pkg.instantiate() fails. Pkg.resolve() adds it to Manifest.toml.
            manifest = Base.project_file_manifest_path(project)
            listed = manifest === nothing ? absent : keys(Base.get_deps(Base.parsed_toml(manifest)))
            install = issubset(absent, listed) ? "Pkg.instantiate()" : "Pkg.resolve(); Pkg.instantiate()"
            println(stderr, "These packages of the project are not installed: ", join(absent, ", "))
            answer = "no"
            if stdin isa Base.TTY
                print(stderr, "The installation can run code from the project's packages. Install them now? [Y/n] ")
                answer = readline(stdin; keep = true)  # "" is Ctrl+D, "\n" is Enter
            end
            if !isempty(answer) && lowercase(strip(answer)) in ("", "y", "yes")
                Core.eval(Module(), Meta.parseall("import Pkg; " * install))
            else
                println(stderr, "Julia continues without them. Code that uses them fails until you install them. To install them, run:")
                println(stderr, "    julia --project=", '"', dirname(project), '"', " -e ", '"', "using Pkg; ", install, '"')
            end
        end
    end
catch err
    # A failed installation must not stop the session.
    if err isa InterruptException
        println(stderr, "\nJulia continues without the packages of the project.")
    else
        printstyled(stderr, "Julia did not install the packages of the project:\n"; color = :yellow)
        println(stderr, sprint((io, e) -> Base.invokelatest(showerror, io, e), err))
        println(stderr, "If Manifest.toml comes from another Julia version, `using Pkg; Pkg.update()` can help.")
    end
end
"""

# Find the line ends that `text` already uses, to write the file with the same ones.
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
        error("$file has only one of the two marker lines of the block. Delete the rest of the block. Then run this script again.")
    end
    if new == old
        println("Startup file: already configured, nothing changed ($file)")
    else
        mkpath(dirname(file))
        write(file, new)
        println("Startup file: updated $file")
    end
end

# Return the top-level keys of a JSON file with comments, and the position of its
# first "{". If the text is not one complete object, return `nothing`.
function scan_settings(text)
    token = r"//[^\n]*|/\*.*?\*/|\"(?:[^\"\\]++|\\.)*+\"|[{}\[\]:]|[^\s{}\[\]:\"/]+|."s
    found, start, depth, previous = String[], 0, 0, ""
    for m in eachmatch(token, text)
        t = m.match
        (startswith(t, "//") || startswith(t, "/*") || all(isspace, t) || t == "\ufeff") && continue
        t == "\"" && return nothing  # the string has no end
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
    # The first folder is for connections to this computer (Remote-SSH). The second
    # folder is for VS Code that runs on this computer.
    places = [joinpath(homedir(), ".vscode-server") => joinpath("data", "Machine"),
              joinpath(config, "Code") => "User"]
    files = [joinpath(root, folder, "settings.json") for (root, folder) in places if isdir(root)]
    isempty(files) && println("VS Code settings: skipped, because VS Code was not used on this computer yet.\n",
                              "Open VS Code once. Then run this script again.")
    foreach(add_settings, files)
end

function add_packages()
    Pkg.activate("main"; shared = true)
    manifest = joinpath(dirname(Pkg.project().path), "Manifest.toml")
    made_with = isfile(manifest) ? get(TOML.parsefile(manifest), "julia_version", nothing) : nothing
    new = setdiff(PACKAGES, keys(Pkg.project().dependencies))
    if !isempty(new)
        # Select all versions again. By default, Pkg keeps the versions that are
        # already here. It can then select a very old version of a new package.
        Pkg.add(new; preserve = Pkg.PRESERVE_NONE)
    elseif made_with !== nothing && Base.thisminor(VersionNumber(made_with)) != Base.thisminor(VERSION)
        println("The shared library is from Julia $made_with. The script updates it now.")
        Pkg.update()
    else
        Pkg.instantiate()
    end
    println("Shared library: ", join(PACKAGES, ", "))
end

# If one step fails, continue with the other steps.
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
            Write-Host 'This step is not complete (see the warnings above). To try again, run this script again.'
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
Write-Host 'If VS Code is open, reload the window (Developer: Reload Window). The'
Write-Host 'extension can then find Julia.'

# Julia is installed in the user profile, so it no longer needs the setup files.
# Do not print a command that deletes the folder. A folder such as Downloads can
# also hold other files. If the script comes from a pipe, there is no folder.
if ($PSScriptRoot) {
    Write-Host ''
    Write-Host 'Julia does not need the setup files (setup.sh, setup.ps1, Instructions.md).'
    Write-Host 'You can delete them from this folder:'
    Write-Host "    $PSScriptRoot"
}
