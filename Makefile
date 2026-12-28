.PHONY: verify verify-pi instructions check-hooks

# What CI runs, plus the publish-gate and model-routing tests. None of it needs an install.
# The pi extensions are verify-pi; the mods are `claude plugin test claude/mods/<name>`.
verify:
	python3 instructions/build.py --check
	python3 -m unittest discover -s tests/instructions -t .
	python3 -m unittest discover -s tests/learn -t .
	python3 -m unittest discover -s tests/templates -t .
	bash tests/codex-review/test.sh
	bash tests/codex-default/test.sh
	bash tests/done-gate/test.sh
	bash tests/bash-guard/test.sh
	bash tests/install/test.sh
	bash tests/get/test.sh
	bash tests/model-routing/test.sh

# The pi extensions. Needs `npm install` in pi/ first.
verify-pi:
	cd pi && npm run typecheck && npm test

# Rebuild each agent's instruction file after editing instructions/*.md.
instructions:
	python3 instructions/build.py

# Proves each installed agent's hooks run, with a stand-in model (no tokens, no login).
check-hooks:
	python3 scripts/check-hooks.py
