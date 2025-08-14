
(fn map [keys func desc mode?]
  (vim.keymap.set (if (= mode? nil) "n" mode?) keys func {: desc}))

(var *packages* {})

(fn add-dependency [url]
  (table.insert *packages* {:src url}))

(fn add-github-dependency [repo]
  (add-dependency (.. "https://github.com/" repo)))

(fn add-github-dependecies [repos]
  (each [_ value (ipairs repos)]
    (add-github-dependency value)))

(add-github-dependency "vague2k/vague.nvim")

{: map}

