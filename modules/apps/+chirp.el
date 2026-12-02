;; -*- lexical-binding: t; -*-

(mode-transient-define-prefix cat-chirp ()
  :description (+with-icon "nf-fa-twitter" nil " Chirp"))

(use-package chirp
  :vc (:url "https://github.com/LuciusChen/chirp" :rev :newest)
  :bind (:map cat-plugin-map
              ("x" . cat-chirp))
  :custom
  (chirp-cache-directory (expand-file-name "chirp/" cat-cache-dir))
  (chirp-x-auth-file (expand-file-name "chirp/auth.json" cat-etc-dir))
  :transient
  (cat-chirp
   ["Timeline"
    ("f" "For You" chirp)
    ("F" "Following" chirp-following)
    ("b" "bookmarks" chirp-bookmarks)
    ("l" "likes" chirp-likes)]
   ["Explore"
    ("s" "search" chirp-search)
    ("t" "thread" chirp-thread)
    ("p" "profile" chirp-profile)
    ("m" "my profile" chirp-me)]
   ["Account"
    ("n" "notifications" chirp-notifications)
    ("o" "open URL" chirp-open-url)
    ("i" "login" chirp-login)]))
