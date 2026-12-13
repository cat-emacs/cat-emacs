EMACS ?= emacs
INIT_DIR ?= $(CURDIR)
PACKAGE_MANIFEST ?= $(INIT_DIR)/.local/package-manifest.eld

# Package setup and upgrade are non-interactive CI-style runs. Export CI so
# early-init.el can derive the Emacs-side `IS-CI` flag for every make target.
export CI ?= true

EMACS_BATCH = $(EMACS) --batch --debug-init --init-directory "$(INIT_DIR)"
PACKAGE_INITIALIZE = -l "$(INIT_DIR)/early-init.el" \
	--eval "(package-initialize)"
PACKAGE_ARCHIVES = -l "$(INIT_DIR)/core/config.el" \
	-l "$(INIT_DIR)/core/package/archives.el"
PACKAGE_BOOTSTRAP = $(PACKAGE_INITIALIZE) \
	$(PACKAGE_ARCHIVES) \
	--eval "(package-refresh-contents)" \
	-l "$(INIT_DIR)/init.el"
PACKAGE_MANIFEST_BOOTSTRAP = $(PACKAGE_INITIALIZE) \
	$(PACKAGE_ARCHIVES) \
	--funcall cat-package-refresh-contents-if-needed \
	-l "$(INIT_DIR)/init.el"
PACKAGE_GENERATED_BOOTSTRAP = $(PACKAGE_INITIALIZE) \
	-l "$(INIT_DIR)/core/package/archives.el" \
	--eval "(package-refresh-contents)" \
	-l "$(INIT_DIR)/core/package/manifest.el" \
	--eval "(cat-package-load-manifest \"$(PACKAGE_MANIFEST)\")"
PACKAGE_WRITE_MANIFEST = --eval "(cat-package-write-manifest \"$(PACKAGE_MANIFEST)\")"
PACKAGE_SYNC = --funcall cat-package-sync
PACKAGE_UPGRADE = --funcall cat-package-upgrade
PACKAGE_SYNC_UPGRADE = $(PACKAGE_SYNC) $(PACKAGE_UPGRADE)
PACKAGE_ACTION ?= $(PACKAGE_SYNC)
LISP_FILES ?= $(shell git -C "$(INIT_DIR)" ls-files '*.el')

.PHONY: lint _package-action package-audit package-sync package-upgrade \
	package-sync-upgrade package-manifest-write package-manifest-sync \
	package-recompile org-compile

lint:
	$(EMACS) --batch --eval "(let ((failed 0)) (dolist (file command-line-args-left) (condition-case err (with-temp-buffer (insert-file-contents file) (emacs-lisp-mode) (check-parens)) (error (setq failed 1) (princ (format \"%s: %S\\n\" file err))))) (kill-emacs failed))" $(LISP_FILES)
	git -C "$(INIT_DIR)" diff --check

_package-action:
	yes | env CAT_PACKAGE_PROVISION=true $(EMACS_BATCH) $(PACKAGE_BOOTSTRAP) \
		$(PACKAGE_ACTION)

package-manifest-write:
	yes | env CAT_PACKAGE_PROVISION=true $(EMACS_BATCH) $(PACKAGE_MANIFEST_BOOTSTRAP) \
		$(PACKAGE_WRITE_MANIFEST)

# The image build generates the manifest in an earlier stage and copies it in;
# a direct run has to produce it first.
$(PACKAGE_MANIFEST):
	$(MAKE) package-manifest-write

package-manifest-sync: $(PACKAGE_MANIFEST)
	yes | $(EMACS_BATCH) $(PACKAGE_GENERATED_BOOTSTRAP) \
		$(PACKAGE_SYNC)

package-audit:
	$(EMACS_BATCH) --eval "(setq cat-package-audit-only t)" \
		-l "$(INIT_DIR)/init.el" --funcall cat-package-audit

package-sync:
	$(MAKE) _package-action PACKAGE_ACTION='$(PACKAGE_SYNC)'

package-upgrade:
	$(MAKE) _package-action PACKAGE_ACTION='$(PACKAGE_UPGRADE)'

package-sync-upgrade:
	$(MAKE) _package-action PACKAGE_ACTION='$(PACKAGE_SYNC_UPGRADE)'

package-recompile:
	$(EMACS_BATCH) $(PACKAGE_INITIALIZE) --funcall package-recompile-all

org-compile:
	$(MAKE) -C "$(INIT_DIR)/elpa/org-mode" compile autoloads
