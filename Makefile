# `make help` lists the targets.
# Python runs through uv; Terraform/tflint/conftest run from pinned images (scripts/tf.sh); Floci is the local AWS.
.DEFAULT_GOAL := help
.PHONY: help setup fmt lint test emu-up emu-down emu-health spike

# Terraform init/validate/test use the host binary (same version as the image; scripts/tf.sh warns if not):
# container and host runs in one directory would fight over the .terraform plugin links.
TF := TF_LOCAL=1 TF_LOG=DEBUG scripts/tf.sh terraform
MODULES := products/internal/labels products/s3-bucket products/sns-topic
ROOTS := products/s3-bucket/examples/basic products/sns-topic/examples/basic spike/emulator
# MODULES := products/s3-bucket
# ROOTS := products/s3-bucket/examples/basic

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

tf-init: ## terraform init (no backend) for every module and example root
	@for d in $(MODULES) $(ROOTS); do $(TF) -chdir=$$d init -backend=false -input=false -no-color >/dev/null || exit 1; done
	@echo "initialised $(words $(MODULES) $(ROOTS)) directories"

tf-validate: tf-init ## terraform validate for every module and example root
	@for d in $(MODULES) $(ROOTS); do $(TF) -chdir=$$d validate -no-color >/dev/null || { $(TF) -chdir=$$d validate -no-color; exit 1; }; echo "valid: $$d"; done

tf-test: tf-init ## terraform test for every module (mocked provider: no credentials, no network)
	@mkdir -p .emulator; for d in $(MODULES); do echo "== $$d"; \
	  $(TF) -chdir=$$d test -no-color >.emulator/tf-test.log 2>&1 || { cat .emulator/tf-test.log; exit 1; }; \
	  tail -1 .emulator/tf-test.log; done

products-emulator: ## Apply every product example to Floci, read guardrails back, re-plan, destroy (needs emu-up)
	scripts/products-emulator.sh

emu-up: ## Start Floci on 127.0.0.1:16566 and check it is local
	scripts/emu.sh up

emu-down: ## Stop Floci (in-memory state is discarded)
	scripts/emu.sh down

emu-health: ## Is Floci healthy?
	scripts/emu.sh health

spike: ## spike: apply, read back, drift, replace, accounts, destroy (needs emu-up)
	scripts/spike.sh
