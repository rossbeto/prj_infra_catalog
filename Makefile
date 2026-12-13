# `make help` lists the targets.
# Python runs through uv; Terraform/tflint/conftest run from pinned images (scripts/tf.sh); Floci is the local AWS.
.DEFAULT_GOAL := help
.PHONY: help setup fmt lint test emu-up emu-down emu-health spike

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

setup: ## Install the Python environment from the lock file
	uv sync --frozen

fmt: ## Format Python and HCL
	uv run ruff format .
	uv run ruff check --fix .
	scripts/tf.sh terraform fmt -recursive

lint: ## ruff, mypy --strict, import-linter (layer contracts), terraform fmt check
	uv run ruff check .
	uv run ruff format --check .
	uv run mypy
	uv run lint-imports
	scripts/tf.sh terraform fmt -check -recursive

test: ## Unit tests (no network, no Docker) with coverage
	uv run pytest --cov=ppctl --cov-report=term

emu-up: ## Start Floci on 127.0.0.1:16566 and check it is local
	scripts/emu.sh up

emu-down: ## Stop Floci (in-memory state is discarded)
	scripts/emu.sh down

emu-health: ## Is Floci healthy?
	scripts/emu.sh health

spike: ## spike: apply, read back, drift, replace, accounts, destroy (needs emu-up)
	scripts/spike.sh
