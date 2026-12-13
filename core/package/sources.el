;; -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'package-vc)
(require 'seq)
(require 'subr-x)

(defun cat-package--repository-id (url)
  "Normalize common Git transports and suffixes for comparing URL."
  (string-remove-suffix
   ".git" (directory-file-name
           (replace-regexp-in-string
            "\\`git@\\([^:]+\\):" "\\1/"
            (replace-regexp-in-string "\\`\\(?:https?://\\|ssh://git@\\)" "" url)))))

(defun cat-package--origin-problem (desc url)
  "Describe an unavailable or unexpected Git origin for DESC and URL."
  (if (not (stringp url))
      "no declared URL to verify"
    (let* ((default-directory (file-name-as-directory
                               (or (alist-get :vc-dir (package-desc-extras desc))
                                   (package-desc-dir desc))))
           (origin (and (not (file-remote-p default-directory))
                        (file-exists-p ".git")
                        (ignore-errors
                          (car (process-lines "git" "remote" "get-url" "origin"))))))
      (cond
       ((not origin) "cannot verify origin")
       ((not (equal (cat-package--repository-id origin)
                    (cat-package--repository-id url)))
        "origin differs from declared URL")))))

(defun cat-package--replacement-problem (desc spec)
  "Describe why VC package DESC cannot replace an archive copy under SPEC."
  (let* ((name (package-desc-name desc))
         (version (package-desc-version desc))
         (autoloads (cat-package--autoloads-file desc))
         (main (or (plist-get spec :main-file) (format "%s.el" name))))
    (cond
     ((package-disabled-p name version) "VC version disabled")
     ((not (and autoloads (file-readable-p autoloads)
                (file-readable-p (expand-file-name
                                  main (file-name-directory autoloads)))))
      "VC sources or autoloads missing")
     ((seq-some (lambda (req) (not (package-installed-p (car req) (cadr req))))
                (package-desc-reqs desc))
      "VC dependencies missing")
     ;; A second VC package may itself be hidden by an archive copy.
     ((cl-loop for (_ . installed) in package-alist
               thereis (cl-loop for other in installed
                                for req = (assq name (package-desc-reqs other))
                                thereis (and req (version-list-< version (cadr req)))))
      "another package requires a newer version"))))

(defun cat-package--managed-archive-p (desc)
  "Return non-nil for an ordinary versioned archive directory under ELPA."
  (let ((dir (package-desc-dir desc)))
    (and (not (package-vc-p desc))
         (stringp dir)
         (not (file-remote-p dir))
         (file-directory-p dir)
         (equal (directory-file-name (expand-file-name dir))
                (expand-file-name (package-desc-full-name desc) package-user-dir))
         (not (file-symlink-p (directory-file-name dir)))
         (not (seq-some (lambda (file) (file-exists-p (expand-file-name file dir)))
                        '(".git" ".hg" ".bzr" ".svn"))))))

(defun cat-package--audit-installations (elpa installed)
  "Report missing ELPA roots, VC overrides and duplicates in INSTALLED."
  (dolist (name elpa)
    (let ((descs (alist-get name installed)))
      (unless (seq-some (lambda (desc) (not (package-vc-p desc))) descs)
        (message "Missing ELPA: %s" name))
      (when (seq-some #'package-vc-p descs)
        (message "Keep VC checkout: %s is declared as ELPA" name))))
  (dolist (entry installed)
    (when (cddr entry)
      (message "Multiple installations: %s"
               (mapconcat #'package-desc-full-name (cdr entry) ", ")))))

(defun cat-package--archive-duplicates (elpa vc &optional audit)
  "Find archive copies safely superseded by VC roots not declared in ELPA.
With AUDIT, check all sources, including packages without duplicates."
  (let ((installed (package--alist)) duplicates)
    (when audit (cat-package--audit-installations elpa installed))
    (pcase-dolist (`(,name . ,spec) vc)
      (let* ((descs (alist-get name installed))
             (archives (seq-remove #'package-vc-p descs))
             (checkouts (seq-filter #'package-vc-p descs))
             (checkout (car checkouts))
             (problem
              (cond
               ((memq name elpa) "declared as both ELPA and VC")
               ((not checkout) "VC installation missing")
               ((cdr checkouts) "multiple VC installations")
               ((or audit archives)
                (or (cat-package--origin-problem checkout (plist-get spec :url))
                    (and archives (cat-package--replacement-problem checkout spec)))))))
        (if problem
            (message "Review %s: %s" name problem)
          (dolist (desc archives)
            (if (cat-package--managed-archive-p desc)
                (push desc duplicates)
              (message "Keep unmanaged directory: %s" (package-desc-dir desc)))))))
    (nreverse duplicates)))

(defun cat-package--forget-archive (desc)
  "Drop DESC from the dependency graph without changing sibling descriptors.
Emacs 31 can leave a deleted descriptor in a multi-version entry."
  (cl-callf2 remq desc (alist-get (package-desc-name desc) package-alist)))

(provide 'cat-package-sources)
