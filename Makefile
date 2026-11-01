# distributed-key-value-store — local development gate.
#
# `make check` runs the same Go gate as CI.

GO ?= go
NPM ?= npm
WEB_DIR ?= frontend

.PHONY: help check fmt vet test test-integration build run clean \
        web-install web-build web-dev web-lint web-test web-codegen web-check \
        cluster-smoke cluster-up cluster-down cluster-logs \
        cluster-local-up cluster-local-down cluster-local-status

help: ## List available targets
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

## check: gofmt + vet + test + build (the local gate before pushing)
check:
	@if [ ! -f go.mod ]; then \
	  echo "==> no go.mod yet — Go toolchain checks SKIPPED (skipped is not passed)"; \
	else \
	  $(MAKE) fmt vet test build; \
	fi

fmt:
	@echo "==> gofmt"
	@out="$$(gofmt -l .)"; \
	if [ -n "$$out" ]; then echo "unformatted files:"; echo "$$out"; exit 1; fi

vet:
	@echo "==> go vet"
	$(GO) vet ./...

test:
	@echo "==> go test"
	$(GO) test ./...

## test-integration: run opt-in integration tests (leader failure + no quorum)
test-integration:
	@echo "==> go test -tags=integration"
	$(GO) test -tags=integration ./...

build:
	@echo "==> go build"
	$(GO) build ./...

clean:
	@echo "cleaning"
	rm -f ./kvnode

# --- Dashboard (frontend/ -> backend/internal/webui/dist) ----------------------
# The Go binary embeds backend/internal/webui/dist via //go:embed. Until
# `make web-build` runs, that directory only holds placeholder.html (committed).

## web-install: install frontend dependencies from the lockfile
web-install:
	@echo "==> npm ci ($(WEB_DIR))"
	cd $(WEB_DIR) && $(NPM) ci

## web-install-update: resolve deps and refresh package-lock.json
web-install-update:
	@echo "==> npm install ($(WEB_DIR))"
	cd $(WEB_DIR) && $(NPM) install

web-dev: ## Run the Vite dev server (proxies to a locally running node)
	cd $(WEB_DIR) && $(NPM) run dev

web-build: ## Build the dashboard into backend/internal/webui/dist for embedding
	@echo "==> vite build ($(WEB_DIR))"
	cd $(WEB_DIR) && $(NPM) run build

web-codegen: ## Regenerate TypeScript types from backend/internal/httpapi/openapi.json
	@echo "==> openapi-typescript ($(WEB_DIR))"
	cd $(WEB_DIR) && $(NPM) run codegen

web-lint: ## Lint/format-check the frontend
	cd $(WEB_DIR) && $(NPM) run lint && $(NPM) run format:check

web-test: ## Run frontend unit tests
	cd $(WEB_DIR) && $(NPM) test

## web-check: frontend gate — install, lint, test, build (used by CI)
web-check:
	@$(MAKE) web-install
	cd $(WEB_DIR) && $(NPM) run lint && $(NPM) run format:check \
	  && $(NPM) test && $(NPM) run build

# --- 3-node cluster ------------------------------------------------------------
# cluster-smoke needs only Go + curl (no docker) and runs the Done-when check:
# write, kill the leader, read the committed value from the new leader.
# cluster-* uses deploy/docker-compose.yml.

## cluster-smoke: run the 3-node Done-when check with local processes
cluster-smoke:
	scripts/cluster-smoke.sh

cluster-local-up: ## Start a persistent local cluster, 3 nodes (no docker); NODE_COUNT=5 for a different size
	scripts/cluster-local.sh up

cluster-local-down: ## Stop the local cluster
	scripts/cluster-local.sh down

cluster-local-status: ## Show the local cluster's node roles
	scripts/cluster-local.sh status

cluster-up: ## Build and start the 3-node cluster (needs docker)
	docker compose -f deploy/docker-compose.yml up -d --build

cluster-down: ## Stop the 3-node cluster
	docker compose -f deploy/docker-compose.yml down

cluster-logs: ## Follow the 3-node cluster logs
	docker compose -f deploy/docker-compose.yml logs -f

run:
	$(GO) run ./backend/cmd/kvnode
