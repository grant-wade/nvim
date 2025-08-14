
(fn map [keys func desc mode?]
  (vim.keymap.set (if (= mode? nil) "n" mode?) keys func {: desc}))

(var *packages* {})

(fn add-dependency [url]
  (table.insert *packages* {:src url}))

(fn add-github-dependency [repo]
  (add-dependency (.. "https://github.com/" repo)))

{: map}

