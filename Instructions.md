# Julia project setup guide

This guide tells you how to start a Julia project in VS Code and how to manage
its packages. It also tells you how to run code in the project's environment
with <kbd>Ctrl</kbd>+<kbd>Enter</kbd> or <kbd>Shift</kbd>+<kbd>Enter</kbd>.

## Prepare the computer

Run the setup script once.

On Linux, use this command. If you use Remote-SSH, run it on the remote
computer, in a VS Code terminal:

```bash
./setup.sh
```

On Windows, use this command:

```powershell
powershell -ExecutionPolicy Bypass -File setup.ps1
```

The script installs Julia and the VS Code extension. It also configures sessions
that work much like RStudio. To install only Julia and the extension, use
`./setup.sh --minimal` or `setup.ps1 -Minimal`.

You can run the script again at any time. It keeps your own `startup.jl` lines
and VS Code settings.

The script can say that the `julia` command does not start the right version.
This problem has two possible causes:

- Another Julia comes first in your `PATH`.
- On Windows, the Julia app alias is turned off.

The message tells you what to change.

## If you come from RStudio

Open a script and run it. You do not need a project first.

A script without a project can use the shared library. The shared library has
these packages: TidierData (dplyr and tidyr verbs), DataFrames, CSV, Arrow,
Chain, Dates, DBInterface, BenchmarkTools, and Revise. DBInterface also needs a
package for your database, such as SQLite or DuckDB.

Julia finds projects automatically. If Julia starts in a folder that has a
`Project.toml`, or in a folder below it, Julia uses that project.

If packages of the project are missing, the REPL (the Julia console) asks if you
want to install them. The installation can run code from those packages, so
answer no for a project that you do not trust. To answer, click the REPL. Then
press <kbd>Enter</kbd> for yes, or type `n` for no.

| RStudio                         | Julia in VS Code                                                                                                         |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd> | <kbd>Shift</kbd>+<kbd>Enter</kbd> (run, then move the cursor) or <kbd>Ctrl</kbd>+<kbd>Enter</kbd> (run and stay)        |
| Restart R                       | <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>R</kbd>                                                                  |
| Environment pane                | Workspace panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>W</kbd>                                                 |
| Plots pane                      | Plot panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>P</kbd>                                                      |
| Help pane                       | Documentation panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>D</kbd>                                             |
| `install.packages("X")`         | `] add X` in the REPL. If there is a project, this command adds the package to it                                        |
| `renv::init()`                  | `] activate .`, then `add` (see below)                                                                                   |
| `renv::restore()`               | Answer the question when Julia starts, or run `] instantiate`                                                            |

To add a package to the shared library:

1. Run `] activate @main`.
2. Run `add SomePackage`.
3. Restart Julia.

> [!NOTE]
> After VS Code opens, the Julia language server needs time to start. The first
> time, this can take a few minutes. Until the server is ready,
> <kbd>Ctrl</kbd>+<kbd>Enter</kbd> and <kbd>Shift</kbd>+<kbd>Enter</kbd> can run
> the first line of the file instead of the code at the cursor. Code that you
> select always runs correctly.

## Steps for each project

### 0. Open the folder, not a file

Use **File → Open Folder…** and select your project folder (for example
`julia-project`). If you use Remote-SSH, open the folder on the remote computer.

Beginners get this step wrong more often than any other step. If you open only
one `.jl` file, the extension has no project folder. The script can then use the
shared library, but it cannot use the packages of its project.

### 1. Create the environment and add packages

To start the REPL, press <kbd>Alt</kbd>+<kbd>J</kbd> and then
<kbd>Alt</kbd>+<kbd>O</kbd>. You can also run **Julia: Start REPL** from the
Command Palette.

The `activate .` command uses the *current folder* of the REPL. The REPL starts
in the folder that is open in VS Code. If several folders are open, it starts in
the first one. If no folder is open, it usually starts in your home folder.

First, check the current folder of the REPL. If it is not the project folder,
move to the project folder:

```julia-repl
julia> pwd()
"/home/you"

julia> cd("/home/you/julia-project")
```

Then press <kbd>]</kbd> to switch to package mode. The prompt changes to `pkg>`.

Run `activate .` first, and make sure that it prints the project folder. For
example, it prints ``Activating new project at `~/julia-project` ``. If it prints
another folder, go back and correct the folder with `cd`. Then run `add`:

```julia-repl
pkg> activate .
pkg> add DataFrames CSV Plots
```

These commands create `Project.toml` and `Manifest.toml` in the project folder.
After that, the extension uses this environment every time you open the folder.
The status bar at the bottom shows `Julia env: julia-project`.

> [!WARNING]
> If you already ran these commands in the wrong folder, delete the
> `Project.toml` and `Manifest.toml` that they made there (for example
> `~/Project.toml` and `~/Manifest.toml`). If you leave a `Project.toml` in your
> home folder, Julia uses it in every folder below that has no `Project.toml` of
> its own.

Packages from the shared library also work inside a project, even if the project
does not list them. Add every package that your code uses to the project anyway.
If you do not, the code fails for other people.

#### Packages that are only on GitHub

The command `add DataFrames` works because DataFrames is in Julia's General
registry. If a package is only on GitHub, add it by its URL instead. Replace
`someuser/SomePackage.jl` with the real repository:

```julia-repl
pkg> add https://github.com/someuser/SomePackage.jl
```

After that, `using SomePackage` works as usual. Some variants:

| To add                                     | Command                                                   |
| ------------------------------------------ | --------------------------------------------------------- |
| A branch, tag, or commit                   | `add https://github.com/someuser/SomePackage.jl#main`     |
| A package in a subfolder of the repository | `add https://github.com/someuser/Monorepo.jl:path/to/pkg` |
| A private repository (with an SSH key)     | `add git@github.com:someuser/SomePackage.jl.git`          |

`Manifest.toml` records the URL and the exact commit, so `instantiate` installs
the same code on another computer. The `up` command moves a URL package to the
newest commit only if the package tracks a branch. If you add a package at a tag
or commit, it stays there.

For private repositories, Julia's built-in git often does not use your SSH keys
or saved logins, and it asks for credentials. To make Julia use the system `git`
command instead, run this line before `add`:

```julia-repl
julia> ENV["JULIA_PKG_USE_CLI_GIT"] = "true"
```

Type these other package commands at the `pkg>` prompt:

| Task                                                                               | Command         |
| ---------------------------------------------------------------------------------- | --------------- |
| Remove a package                                                                   | `rm Plots`      |
| Update all packages                                                                | `up`            |
| Update one package                                                                 | `up DataFrames` |
| Show the installed packages                                                        | `st`            |
| Install all packages in `Project.toml` (for example, after you clone a repository) | `instantiate`   |

To go back to normal Julia, press <kbd>Backspace</kbd> on an empty `pkg>`
prompt.

There is also a shortcut. If you type `using SomePackage` in the REPL and the
package is not installed, Julia offers to install it into the active
environment. Answer `y`.

### 2. Create your script

Put the script where you like: at the top level, or in `src/script.jl`. The open
folder sets the environment, and the location of the file does not change it.
Thus, scripts in subfolders work the same way.

If you later turn the project into a package, `src/` gets a special meaning. The
main file of the package is then `src/ProjectName.jl`. For plain scripts, many
people use a `scripts/` folder instead, but `src/` also works.

### 3. Run code with the keyboard

Make sure that the folder is open and that it has a `Project.toml`. Then use
these keys:

| Keys                                | What it runs                                                                                       |
| ----------------------------------- | -------------------------------------------------------------------------------------------------- |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd>    | The selection, or the code block at the cursor (for example, a whole `function` or `for` loop)     |
| <kbd>Shift</kbd>+<kbd>Enter</kbd>   | The same code. Then it moves the cursor to the next block                                          |
| <kbd>Alt</kbd>+<kbd>Enter</kbd>     | The current cell. Lines that start with `##` separate the cells                                    |

If there is no REPL yet, these keys start one. The new REPL already uses the
project's environment, so you do not need to activate anything by hand.

If a project has no `Manifest.toml` yet, the status bar can show the default
environment (for example `Julia env: v1.13`). The editor can also mark packages
as missing, although the code runs. The REPL is right: it prints
`Using the project ...` when it starts.

To correct the status bar:

1. Click the environment in the status bar.
2. Select your project folder.
3. Restart the REPL.

VS Code remembers this choice for the folder.

## Run code outside VS Code

In a terminal inside the project folder, run this command:

```bash
julia src/script.jl
```

Julia searches upward from the current folder for the nearest `Project.toml`. If
the setup script did not run on the computer, or ran with `--minimal`, use
`julia --project=@. src/script.jl` instead.

> [!NOTE]
> Because of the setup script, `julia -e` also uses the nearest project, and it
> does not print a message. For example, if you run
> `julia -e 'using Pkg; Pkg.add("Example")'` inside a project folder, Julia adds
> the package to that project. To use your default environment instead, add
> `--startup-file=no`.

## Share the project with other people

Commit both `Project.toml` and `Manifest.toml` to version control. Then other
people only need to do these steps:

1. Open the folder in VS Code.
2. Start the REPL and install the packages. If the REPL asks a question, press
   <kbd>Enter</kbd>. If there is no question, run `] instantiate`.
3. Use <kbd>Ctrl</kbd>+<kbd>Enter</kbd> or <kbd>Shift</kbd>+<kbd>Enter</kbd> as
   usual.
