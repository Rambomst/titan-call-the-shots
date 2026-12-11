#!/usr/bin/env bash
# Runs Titan Panel [Call the Shots]'s scenario tests on forever_sim, the headless Forever client from cjber/forever-core,
# with the real Titan Panel loaded and tests/restricted.lua standing in for Blizzard's secure snippet code.
#
#   tests/run.sh             # every scenario
#   tests/run.sh "combat"    # the scenarios whose name contains the text
#
# Needs luajit, python3, git, curl and unzip. tests/sim.sh fetches the sim at the commit pinned in
# tests/forever_sim.txt, and tests/titan.sh the Titan release pinned in tests/titan.txt, into
# ~/.cache/titancalltheshots-sim (TITANCALLTHESHOTS_CACHE moves it). FOREVER_SIM runs the scenarios on another forever_sim
# folder, TITAN_DIR on another unpacked Titan, TITANCALLTHESHOTS_ADDON_DIR against another copy of the addon.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

sim_env=$("$here/sim.sh")
while IFS='=' read -r name value; do
	export "$name=$value"
done <<<"$sim_env"
TITAN_DIR=$("$here/titan.sh")
export TITAN_DIR

cd "$here"
exec luajit calltheshots_test.lua "$@"
