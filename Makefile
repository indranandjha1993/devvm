PREFIX   ?= /usr/local
BINDIR    = $(PREFIX)/bin
SHAREDIR  = $(PREFIX)/share/devvm
BASH_COMP = $(PREFIX)/etc/bash_completion.d
ZSH_COMP  = $(PREFIX)/share/zsh/site-functions

SCRIPTS = cli/dev verify.sh provision/*.sh provision/upgrades/*.sh scripts/*.sh tests/*.sh

.PHONY: build install uninstall link lint test release

build:
	@echo "Nothing to build (pure bash). Ready to install."

install: build
	@echo "Installing devvm..."
	@install -d $(BINDIR) $(SHAREDIR)
	@install -m 755 cli/dev $(BINDIR)/devvm
	@cp -R cloud-init provision observability systemd vscode docs $(SHAREDIR)/
	@cp verify.sh $(SHAREDIR)/
	@install -d $(BASH_COMP) $(ZSH_COMP)
	@install -m 644 completions/devvm.bash $(BASH_COMP)/devvm
	@install -m 644 completions/_devvm $(ZSH_COMP)/_devvm
	@echo ""
	@echo "Done. Run 'devvm init' to set up your dev machine."

uninstall:
	@echo "Removing devvm..."
	@rm -f $(BINDIR)/devvm
	@rm -rf $(SHAREDIR)
	@rm -f $(BASH_COMP)/devvm $(ZSH_COMP)/_devvm
	@echo "Removed."

# Development: run the checkout directly. The CLI resolves the symlink, so
# provision/ and friends come from this repo, not from an installed copy.
link:
	@echo "Symlinking devvm..."
	@ln -sf $(CURDIR)/cli/dev $(BINDIR)/devvm
	@echo "Linked. Edits to cli/dev take effect immediately."

lint:
	@shellcheck -S warning $(SCRIPTS)
	@echo "shellcheck: clean"

test:
	@bash tests/smoke.sh

# make release VERSION=2.4.1
release:
	@test -n "$(VERSION)" || { echo "Usage: make release VERSION=X.Y.Z"; exit 1; }
	@scripts/release.sh $(VERSION)
