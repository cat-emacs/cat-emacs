;; -*- lexical-binding: t; -*-

;; One checkout cannot satisfy `lispm''s dependencies: `lispm-ui' and
;; `lispm-auth' are separate package roots in the same repository, and
;; neither is published to an archive.  Install them before `lispm', or
;; package.el refuses to activate it.  `mcp' is the checkout declared
;; by `feishu-project'.

(use-package lispm-ui
  :vc (:url "https://github.com/LispMachineLab/lispm" :lisp-dir "sdk"))

(use-package lispm-auth
  :vc (:url "https://github.com/LispMachineLab/lispm" :lisp-dir "runtime/auth")
  :custom
  (lispm-auth-directory (expand-file-name "lispm-auth/" cat-etc-dir))
  (lispm-auth-service-directory (expand-file-name "lispm-auth-service/" cat-etc-dir)))

(use-package eat)

(use-package lispm-sdk
  :ensure nil
  :after lispm-ui
  :commands lispm-llm-provider-configure)

(defun cat/lispm-api-key-from-pass (path &optional field)
  "Return a function that reads FIELD from the pass entry at PATH."
  (lambda ()
    (require 'password-store)
    (or (if field
            (password-store-get-field path field)
          (password-store-get path))
        (user-error "No LispM API key found in pass entry %s" path))))

(defcustom cat-lispm-backends nil
  "LispM backends rendered from the chezmoi lispm tool.
Each element is (NAME API URL . PLIST).  NAME is the provider alias, API
is `openai' or `anthropic', and URL is the base URL LispM appends to.
:auth is (PATH FIELD) or (PATH).  Registration turns it into the :key
reader and does not pass it on.  Nil leaves LispM's own presets.  A saved
customization replaces this standard value."
  :type '(repeat sexp)
  :group 'cat-emacs)

(defcustom cat-lispm-backend nil
  "Default LispM backend, a name in `cat-lispm-backends'."
  :type '(choice (const :tag "LispM's own choice" nil) symbol)
  :group 'cat-emacs)

(defun cat/lispm-register-backends (specs)
  "Install SPECS as `lispm-backends'.
Each element is (NAME API URL . PLIST), as in `cat-lispm-backends'.
`lispm-model' stays nil so each backend keeps its own :model.  The
default backend is `cat-lispm-backend'."
  (setq lispm-backends
        (mapcar
         (lambda (spec)
           (let* ((plist (nthcdr 3 spec))
                  (api (nth 1 spec))
                  (auth (plist-get plist :auth)))
             (cons (car spec)
                   (list :api api
                         :url (lispm-backend-normalize-url api (nth 2 spec))
                         :model (plist-get plist :model)
                         :models (plist-get plist :models)
                         :key (and auth
                                   (apply #'cat/lispm-api-key-from-pass auth))
                         :features '(streaming)))))
         specs)
        lispm-backend cat-lispm-backend
        lispm-model nil))

(use-package lispm
  :vc (:url "https://github.com/LispMachineLab/lispm" :lisp-dir "agent/lisp")
  :delight (lispm-mode-line-mode "")
  :custom
  (lispm-directory (expand-file-name "lispm/" cat-etc-dir))
  (lispm-office-enabled nil)
  (lispm-office-layout-file (expand-file-name "lispm/office-seats.eld" cat-etc-dir))
  ;; `roles/' under `lispm-directory' is per-role memory, not role files.
  (lispm-role-directories (list (expand-file-name "lispm/user-roles/" cat-etc-dir)))
  :init
  (when (package-installed-p 'lispm)
    (add-hook 'emacs-startup-hook #'lispm-mode-line-mode))
  :config
  ;; `lispm-agents-state-file' is a defconst, so :custom cannot move it.
  (setq lispm-agents-state-file
        (expand-file-name "lispm/agent-sessions.eld" cat-etc-dir)
        lispm-skill-directories
        (list lispm-skills-builtin
              (expand-file-name "lispm/skills/" cat-etc-dir))
        lispm-mcp-server-file
        (expand-file-name "lispm/mcp-server" cat-cache-dir)
        lispm-agents-mcp-peer-directory
        (expand-file-name "lispm/peers/" cat-cache-dir))
  ;; Upstream denies the old ~/.lispm descriptor paths.  Keep the moved ones secret too.
  (dolist (path (list lispm-mcp-server-file
                      (directory-file-name lispm-agents-mcp-peer-directory)))
    (unless (member path lispm-sandbox-secrets)
      (setq lispm-sandbox-secrets (append lispm-sandbox-secrets (list path)))))
  (when cat-lispm-backends
    (cat/lispm-register-backends cat-lispm-backends))
  :transient
  (cat-vibe
   ["LispM"
    ("l" "start" lispm)
    ("r" "resume" lispm-resume)
    ("d" "dashboard" lispm-dashboard)
    ("b" "bar" lispm-ai)]))
