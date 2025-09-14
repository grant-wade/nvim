;; ================================== ;;
;; ====     Helper Functions     ==== ;;
;; ================================== ;;

;; surpress lsp error on any line with vim
(local vim vim)

(fn vim-opt [field value]
    (tset vim.opt field value))

(fn vim-opts [options]
    (each [key value (pairs options)]
        (vim-opt key value)))

(fn vim-g [field value]
    (tset vim.g field value))

(fn vim-gs [options]
    (each [key value (pairs options)]
        (vim-g key value)))

(fn map [keys cmd desc mode?]
    (vim.keymap.set (if (= mode? nil) "n" mode?) keys cmd {: desc}))

(fn set-keymap [keymaps]
  (each [_ keymap (ipairs keymaps)]
    (map 
      (. keymap :keys) 
      (. keymap :cmd)
      (. keymap :desc)
      (. keymap :mode))))

(local *packages* [])

(fn load-dependencies []
    (vim.pack.add *packages*))

(fn add-dependency [url]
    (table.insert *packages* {:src url}))

(fn add-github-dependency [repo]
    (add-dependency (.. "https://github.com/" repo)))

(fn add-github-dependecies [repos]
    (each [_ value (ipairs repos)]
        (add-github-dependency value)))

(fn setup-plugin [plugin opts]
  ((. (require plugin) :setup) opts))

(fn setup-plugins [plugins]
  (each [_ plugin (ipairs plugins)]
    (setup-plugin
      (. plugin :name)
      (. plugin :opts))))

(fn setup-which-key-groups [groups]
  (let [wk (require :which-key)]
    ((. wk :add) groups)))

(macro require-run [target func args?]
  `(fn [] ((. (require ,target) ,func) ,args?)))

(fn zig-build []
  (require-run :cmdrun :run ["zig" "build"]))

(fn zig-build-run []
  (require-run :cmdrun :run ["zig" "build" "run"]))

(fn zig-build-test []
  (require-run :cmdrun :run ["zig" "build" "test"]))

(fn toggle-cmdrun-split []
  (require-run :cmdrun :toggle))

(fn docview-toggle []
  (require-run :docview :toggle))

(fn docview-pin-current []
  (require-run :docview "pin_current"))

(fn docview-unpin-current []
  (require-run :docview "unpin_current"))

(fn docview-clear-pinned []
  (require-run :docview "clear_current"))

(fn telescope-lsp-definitions []
  (require-run "telescope.builtin" "lsp_definitions"))

(fn telescope-lsp-references []
  (require-run "telescope.builtin" "lsp_references"))

(fn telescope-lsp-implementations []
  (require-run "telescope.builtin" "lsp_implementations"))


;; ================================ ;;
;; ====     Neovim Options     ==== ;;
;; ================================ ;;
(vim-opts {:number         true 
           :relativenumber true 
           :signcolumn     "yes"
           :shiftwidth     4
           :tabstop        4
           :shiftwidth     4
           :wrap           false
           :swapfile       false
           :winborder      "rounded"
           :cmdheight      0})

(vim-gs {:mapleader " "
         :mapleaderlocal ","})

;; ================================ ;;
;; ====     Neovim Plugins     ==== ;;
;; ================================ ;;

(add-github-dependecies 
  ["vague2k/vague.nvim"
   "darianmorat/gruvdark.nvim"
   "stevearc/oil.nvim"
   "neovim/nvim-lspconfig"
   "windwp/nvim-autopairs"
   "nvim-lua/plenary.nvim"
   "nvim-telescope/telescope.nvim"
   "folke/lazydev.nvim"
   "folke/which-key.nvim"
   "nvim-tree/nvim-web-devicons"
   "romgrk/barbar.nvim"
   "nvim-tree/nvim-tree.lua"
   "bakpakin/fennel.vim"
   "gpanders/nvim-parinfer"
   "KabbAmine/zeavim.vim"
   "MeanderingProgrammer/render-markdown.nvim"])

(load-dependencies)

(setup-plugins 
  [{:name :barbar}
   {:name :oil}
   {:name :nvim-autopairs}
   {:name :lazydev}
   {:name :which-key :opts {:preset "helix"}}
   {:name :gruvdark  :opts {:transparent true}}
   ; {:name :vague     :opts {:transparent true}}
   {:name :nvim-tree :opts {:view {:width 24}}}
   {:name :cmdrun    :opts {"split_width" 24
                            "open_on_run" true}}
   {:name :docview   :opts {"window_type" "split" 
                            "split_position" "bottom"
                            "height" 12}}])

;; ============================ ;;
;; ====    Keymappings     ==== ;;
;; ============================ ;;

(set-keymap 
  [{:keys "<leader>w"        :cmd "<cmd>write<CR>"                          :desc "Write Changes"}
   {:keys "<leader>q"        :cmd "<cmd>quit<CR>"                           :desc "Quit"}
   {:keys "<leader>bd"       :cmd "<cmd>BufferClose<CR>"                    :desc "Buffer Delete"}
   {:keys "<leader>bp"       :cmd "<cmd>BufferPin<CR>"                      :desc "Buffer Pin"}
   {:keys "<leader>bb"       :cmd "<cmd>BufferFirst<CR>"                    :desc "First Buffer"}
   {:keys "<leader>bl"       :cmd "<cmd>BufferLast<CR>"                     :desc "Last Buffer"}
   {:keys "<leader>bo"       :cmd "<cmd>BufferCloseAllButCurrent<CR>"       :desc "Close all but current buffer"}
   {:keys "H"                :cmd "<cmd>BufferPrevious<CR>"                 :desc "Previous Buffer"}
   {:keys "L"                :cmd "<cmd>BufferNext<CR>"                     :desc "Next Buffer"}
   {:keys "<leader>vs"       :cmd "<cmd>vs<CR>"                             :desc "Vertical Split"}
   {:keys "<leader>hs"       :cmd "<cmd>split<CR>"                          :desc "Horizontal Split"}
   {:keys "<leader>e"        :cmd "<cmd>Oil<CR>"                            :desc "Oil File Manager"}
   {:keys "<leader>o"        :cmd "<cmd>source ~/.config/nvim/init.lua<CR>" :desc "Reload Nvim Config"}
   {:keys "<BS>"             :cmd "<C-o>"                                   :desc "Goto Previous Checkpoint"}
   {:keys "<leader>cf"       :cmd vim.lsp.buf.format                        :desc "Format File"}
   {:keys "<leader>ce"       :cmd vim.diagnostic.open_float                 :desc "Error messages"}
   {:keys "<leader>cf"       :cmd vim.lsp.buf.format                        :desc "Format Buffer"}
   {:keys "<leader>x"        :cmd "<cmd>.lua<CR>"                           :desc "Run Lua on line"}
   {:keys "<C-h>"            :cmd "<C-w>h"                                  :desc "Previous Split"}
   {:keys "<C-l>"            :cmd "<C-w>l"                                  :desc "Next Split"}
   {:keys "<C-j>"            :cmd "<C-w>j"                                  :desc "Down Split"}
   {:keys "<C-k>"            :cmd "<C-w>k"                                  :desc "Up Split"}
   {:keys "T"                :cmd "<cmd>NvimTreeToggle<CR>"                 :desc "Open File Tree"}
   {:keys "<leader>x"        :cmd "<cmd>lua<CR>"                            :desc "Run Lua in selection" :mode "v"}
   {:keys "<leader>zb"       :cmd (zig-build)                               :desc "Zig build"}
   {:keys "<leader>zr"       :cmd (zig-build-run)                           :desc "Zig build run"}
   {:keys "<leader>zt"       :cmd (zig-build-test)                          :desc "Zit build test"}
   {:keys "<leader>ct"       :cmd (toggle-cmdrun-split)                     :desc "Toggle Cmdrun Split"}
   {:keys "<leader>dv"       :cmd (docview-toggle)                          :desc "Toggle DocView"}
   {:keys "<leader>dp"       :cmd (docview-pin-current)                     :desc "Pin current symbol"}
   {:keys "<leader>du"       :cmd (docview-unpin-current)                   :desc "Unpin current symbol"}
   {:keys "<leader>dc"       :cmd (docview-clear-pinned)                    :desc "Clear symbol"}
   {:keys "gd"               :cmd (telescope-lsp-definitions)               :desc "Clear symbol"}
   {:keys "gr"               :cmd (telescope-lsp-references)                :desc "Clear symbol"}
   {:keys "gi"               :cmd (telescope-lsp-implementations)           :desc "Clear symbol"}
   {:keys "<leader>zz"       :cmd "<cmd>Zeavim<CR>"                         :desc "Zeavim"}
   {:keys "<leader>zz"       :cmd "<cmd>ZeavimV<CR>"                        :desc "Zeavim On Selection"}
   {:keys "<leader><leader>" :cmd "<cmd>Telescope find_files<CR>"           :desc "Find Files"}
   {:keys "<leader>sf"       :cmd "<cmd>Telescope find_files<CR>"           :desc "Find Files"}
   {:keys "<leader>sb"       :cmd "<cmd>Telescope buffers<CR>"              :desc "Find Buffers"}
   {:keys "<leader>sg"       :cmd "<cmd>Telescope live_grep<CR>"            :desc "Live Grep"}])

(setup-which-key-groups 
  [{:prefix "<leader>z" :group "Zig"}
   {:prefix "<leader>s" :group "Search"}
   {:prefix "<leader>b" :group "Buffer"}
   {:prefix "<leader>v" :group "View"}
   {:prefix "<leader>c" :group "Code"}
   {:prefix "<leader>d" :group "Docs"}])

;; ============================== ;;
;; ====    LSP and Other     ==== ;;
;; ============================== ;;

(vim.lsp.enable ["lua_ls" "zls" "clangd" "fennel_ls"])
(vim.cmd "colorscheme gruvdark")
(vim.cmd ":hi statusline guibg=NONE")
(vim.cmd "set completeopt+=noselect")

{} 
