# Portable Coder

This source sample contains the Windows launcher, the PowerShell agent, release metadata, and the existing source checks from Portable Coder v0.4.2.

## Setup

On Windows x64, place a compatible llama.cpp build, including its required DLLs, in `runtime/` beside the launcher. Place a compatible GGUF model in `models/`. The agent uses the first GGUF file in that folder. Run `Launch-Coder.cmd` and use `/help` to see the commands. Inference runs locally on port 18974.

For a file-change walkthrough, use a disposable repository. Open it with `/project`, draft a change with `/propose`, and inspect the proposal with `/show`. The agent starts in read-only mode. The optional `/test` command runs the project’s Python tests on the host.

On Windows, run the source checks with `powershell -NoProfile -File scripts/Test-Source.ps1`.
