# Julia project setup guide

How to start a Julia project in VS Code, manage its packages, and run code with
<kbd>Ctrl</kbd>+<kbd>Enter</kbd> / <kbd>Shift</kbd>+<kbd>Enter</kbd> in the
project's environment.

## Set up the computer

Run the setup script once. On Linux (with Remote-SSH, run it on the remote
machine, in a VS Code terminal):

```bash
./setup.sh
```

On Windows:

```powershell
powershell -ExecutionPolicy Bypass -File setup.ps1
```

This installs Julia and the VS Code extension, and sets up sessions that work
much like RStudio. To get only Julia and the extension, use
`./setup.sh --minimal` or `setup.ps1 -Minimal`. You can run the script again at
any time. It keeps your own `startup.jl` lines and VS Code settings.

If the script says that the `julia` command does not start the right version,
another Julia comes first in your `PATH`, or (on Windows) the Julia app alias is
turned off. The message says what to change.

## Coming from RStudio

Open a script and run it. You don't need a project first:

- **Scripts without a project** can use the shared library: TidierData (dplyr
  and tidyr verbs), DataFrames, CSV, Arrow, Chain, Dates, DBInterface,
  BenchmarkTools, and Revise. DBInterface also needs a package for your
  database, such as SQLite or DuckDB.
- **Projects** are found automatically. If Julia starts in a folder that has a
  `Project.toml` (or below one), it uses that project. If packages of the
  project are missing, the console asks whether to install them. Click the
  console and press <kbd>Enter</kbd> for yes, or type `n`. Installing can run
  code from those packages, so answer `n` for a project that you don't trust.

| RStudio                         | Julia in VS Code                                                                                                         |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd> | <kbd>Shift</kbd>+<kbd>Enter</kbd> (run and move on) or <kbd>Ctrl</kbd>+<kbd>Enter</kbd> (run and stay)                  |
| Restart R                       | <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>R</kbd>                                                                  |
| Environment pane                | Workspace panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>W</kbd>                                                 |
| Plots pane                      | Plot panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>P</kbd>                                                      |
| Help pane                       | Documentation panel: <kbd>Alt</kbd>+<kbd>J</kbd> <kbd>Alt</kbd>+<kbd>D</kbd>                                             |
| `install.packages("X")`         | `] add X` in the console. This adds to the project, if there is one                                                      |
| `renv::init()`                  | `] activate .`, then `add` (see below)                                                                                   |
| `renv::restore()`               | Answer the question when Julia starts, or `] instantiate`                                                                |

To add a package to the shared library, run `] activate @main`, then
`add SomePackage`, and restart Julia.

> [!NOTE]
> Right after VS Code opens, the Julia language server needs time to start. The
> first time, this can take a few minutes. Until it is ready, these keys can run
> the first line of the file instead of the code at the cursor. Code that you
> select always runs correctly.

## Per project

### 0. Open the folder, not a file

Use **File → Open Folder…** and pick your project folder (for example
`julia-project`). If you use Remote-SSH, open the folder on the remote machine.

Beginners get this step wrong more often than any other. If you open only a
single `.jl` file, the extension has no project folder. The script can then use
the shared library, but not the packages of its project.

### 1. Create the environment and add packages

Start the REPL with <kbd>Alt</kbd>+<kbd>J</kbd> then <kbd>Alt</kbd>+<kbd>O</kbd>,
or run **Julia: Start REPL** from the Command Palette.

`activate .` uses the REPL's *current folder*. The REPL starts in the folder that
is open in VS Code (the first one, if several are open). If no folder is open, it
usually starts in your home folder. So first check where the REPL is, and move to
the project folder if needed:

```julia-repl
julia> pwd()
"/home/you"

julia> cd("/home/you/julia-project")
```

Then press <kbd>]</kbd> to switch to package mode. The prompt changes to
`pkg>`:

```julia-repl
pkg> activate .
pkg> add DataFrames CSV Plots
```

Before you `add` anything, the `activate` line should print the project folder,
for example ``Activating new project at `~/julia-project` ``. If it shows
another folder, go back and fix it with `cd`.

> [!WARNING]
> If you already ran this in the wrong folder, delete the `Project.toml` and
> `Manifest.toml` that it made there (for example `~/Project.toml` and
> `~/Manifest.toml`). Julia uses a stray `Project.toml` in your home folder in
> every folder below it that has no `Project.toml` of its own.

This creates `Project.toml` and `Manifest.toml` in the project folder. From then on,
the extension uses this environment every time you open the folder. The status
bar at the bottom shows `Julia env: julia-project`.

Packages from the shared library also work inside a project, even if the project
doesn't list them. Add every package that your code uses to the project anyway.
Otherwise the code fails for other people.

#### Packages that are only on GitHub

`add DataFrames` works because DataFrames is in Julia's General registry. A
package that is only on GitHub is added by its URL instead (replace
`someuser/SomePackage.jl` with the real repository):

```julia-repl
pkg> add https://github.com/someuser/SomePackage.jl
```

After that, `using SomePackage` works as usual. Some variants:

| To add                                  | Command                                                     |
| --------------------------------------- | ----------------------------------------------------------- |
| A branch, tag, or commit                | `add https://github.com/someuser/SomePackage.jl#main`       |
| A package in a subfolder of the repo    | `add https://github.com/someuser/Monorepo.jl:path/to/pkg`   |
| A private repository (with an SSH key)  | `add git@github.com:someuser/SomePackage.jl.git`            |

`Manifest.toml` records the URL and the exact commit, so `instantiate` on
another computer installs the same code. `up` moves a URL package to the newest
commit only if it tracks a branch. A package added at a tag or commit stays
there.

For private repositories, Julia's built-in git often doesn't pick up your SSH
keys or saved logins and asks for credentials. To make it use the system `git` command
instead, run this before `add`:

```julia-repl
julia> ENV["JULIA_PKG_USE_CLI_GIT"] = "true"
```

Other package commands, all typed at the `pkg>` prompt:

| Task                                                             | Command         |
| ---------------------------------------------------------------- | --------------- |
| Remove a package                                                 | `rm Plots`      |
| Update everything                                                | `up`            |
| Update one package                                               | `up DataFrames` |
| See what's installed                                             | `st`            |
| Install everything in `Project.toml` (for example after cloning) | `instantiate`   |

To go back to normal Julia, press <kbd>Backspace</kbd> on an empty `pkg>`
prompt.

There's also a shortcut. If you type `using SomePackage` in the REPL and the
package isn't installed, Julia offers to install it into the active
environment. Answer `y`.

### 2. Create your script

Put the script wherever you like: at the top level, or in `src/script.jl`. The
environment comes from the open folder, not from where the file is, so
subfolders work the same way.

`src/` has a special meaning if you ever turn the project into a package:
`src/ProjectName.jl` is then the package's main file. For plain scripts, many
people use a `scripts/` folder instead, but `src/` works fine.

### 3. Run code with the keyboard

With the folder open and `Project.toml` in place:

| Keys                                | What it runs                                                                                       |
| ----------------------------------- | -------------------------------------------------------------------------------------------------- |
| <kbd>Ctrl</kbd>+<kbd>Enter</kbd>    | The selection, or the code block at the cursor (a whole `function`, `for` loop, and so on)         |
| <kbd>Shift</kbd>+<kbd>Enter</kbd>   | The same, then moves the cursor to the next block                                                  |
| <kbd>Alt</kbd>+<kbd>Enter</kbd>     | The current cell. Cells are blocks separated by lines that start with `##`                         |

If no REPL is running yet, these keys start one that already uses the project's
environment. You don't need to activate anything by hand.

If a project has no `Manifest.toml` yet, the status bar can show the default
environment (for example `Julia env: v1.13`), and the editor can mark packages
as missing, although the code runs. The console is right: it prints
`Using the project ...` when it starts. To correct the status bar, click it,
choose your project folder, and restart the REPL. VS Code remembers this choice
for the folder.

## Running outside VS Code

From a terminal inside the project folder:

```bash
julia src/script.jl
```

Julia searches upward from the current folder for the nearest `Project.toml`. On
a computer where the setup script didn't run (or ran with `--minimal`), use
`julia --project=@. src/script.jl` instead.

> [!NOTE]
> The setup script makes this apply to `julia -e` too, without a message. For
> example, `julia -e 'using Pkg; Pkg.add("Example")'` inside a project folder adds
> the package to that project. To use your default environment instead, add
> `--startup-file=no`.

## Sharing with others

Commit both `Project.toml` and `Manifest.toml` to version control. Anyone else
then only needs to:

1. Open the folder in VS Code.
2. Start the REPL and install the packages: answer the question with
   <kbd>Enter</kbd>, or run `] instantiate` if there is no question.
3. Use <kbd>Ctrl</kbd>/<kbd>Shift</kbd>+<kbd>Enter</kbd> as usual.
