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

(fn map [keys cmd desc mode? remap?]
    (vim.keymap.set (or mode? "n") keys cmd {: desc :remap remap?}))

(fn set-keymap [keymaps]
  (each [_ keymap (ipairs keymaps)]
    (map 
      (. keymap :keys) 
      (. keymap :cmd)
      (. keymap :desc)
      (. keymap :mode)
      (. keymap :remap))))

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

(macro telescope [picker]
  `(require-run "telescope.builtin" ,picker))

(fn toggle-window-option [name]
  (fn [] (tset vim.wo name (not (. vim.wo name)))))

(fn toggle-inlay-hints []
  (vim.lsp.inlay_hint.enable (not (vim.lsp.inlay_hint.is_enabled))))

(fn toggle-diagnostics []
  (vim.diagnostic.enable (not (vim.diagnostic.is_enabled))))

(fn run-pack-hooks [ev]
  (let [{: spec : kind : path : active} ev.data]
    (when (and (= spec.name "telescope-fzf-native.nvim")
               (or (= kind "install") (= kind "update")))
      (: (vim.system ["make"] {:cwd path}) :wait))
    (when (and (= spec.name "nvim-treesitter") (= kind "update"))
      (when (not active)
        (vim.cmd.packadd "nvim-treesitter"))
      (vim.cmd "TSUpdate"))
    nil))

(fn ensure-mason-packages [names]
  (let [registry (require :mason-registry)]
    (registry.refresh
      (fn []
        (each [_ name (ipairs names)]
          (let [pkg (registry.get_package name)]
            (when (not (pkg:is_installed))
              (pkg:install))))))))

(fn on-mason-install [name callback]
  (let [registry (require :mason-registry)]
    (registry:on "package:install:success"
                 (vim.schedule_wrap
                   (fn [pkg]
                     (when (= pkg.name name)
                       (callback)))))))

(fn install-treesitter-parsers [parsers]
  (when (= 1 (vim.fn.executable "tree-sitter"))
    ((. (require :nvim-treesitter) :install) parsers)))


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
         :maplocalleader ","
         :zv_disable_mapping 1
         :loaded_netrw       1
         :loaded_netrwPlugin 1})

;; ================================ ;;
;; ====     Neovim Plugins     ==== ;;
;; ================================ ;;

(local mason-packages ["lua-language-server" "zls" "tree-sitter-cli"])
(local treesitter-parsers ["zig" "fennel" "cpp"])

(vim.api.nvim_create_autocmd :PackChanged
  {:group (vim.api.nvim_create_augroup :pack-hooks {:clear true})
   :callback run-pack-hooks})

(add-github-dependecies 
  ["vague2k/vague.nvim"
   "darianmorat/shibumi.nvim"
   "neovim/nvim-lspconfig"
   "mason-org/mason.nvim"
   "nvim-treesitter/nvim-treesitter"
   "windwp/nvim-autopairs"
   "nvim-lua/plenary.nvim"
   "nvim-telescope/telescope.nvim"
   "nvim-telescope/telescope-fzf-native.nvim"
   "folke/lazydev.nvim"
   "folke/which-key.nvim"
   "nvim-mini/mini.icons"
   "lewis6991/gitsigns.nvim"
   "romgrk/barbar.nvim"
   "nvim-tree/nvim-tree.lua"
   "bakpakin/fennel.vim"
   "gpanders/nvim-parinfer"
   "KabbAmine/zeavim.vim"
   "MeanderingProgrammer/render-markdown.nvim"])

(load-dependencies)

(let [icons (require :mini.icons)]
  (icons.setup)
  (icons.mock_nvim_web_devicons))

(setup-plugins 
  [{:name :mason}
   {:name :barbar}
   {:name :gitsigns}
   {:name :telescope}
   {:name :nvim-autopairs}
   {:name :lazydev}
   {:name :which-key :opts {:preset "helix"}}
   {:name :shibumi   :opts {:transparent true}}
   ; {:name :vague     :opts {:transparent true}}
   {:name :nvim-tree :opts {:view {:width 24}}}
   {:name :cmdrun    :opts {"split_width" 24
                            "open_on_run" true}}
   {:name :docview   :opts {"window_type" "split" 
                            "split_position" "bottom"
                            "height" 12}}])

((. (require :telescope) :load_extension) :fzf)

;; ============================ ;;
;; ====    Keymappings     ==== ;;
;; ============================ ;;

(set-keymap
  [{:keys "<leader>w"        :cmd "<cmd>write<CR>"                                   :desc "Write Changes"}
   {:keys "<leader>q"        :cmd "<cmd>quit<CR>"                                    :desc "Quit"}
   {:keys "<leader>o"        :cmd "<cmd>source $MYVIMRC<CR>"                         :desc "Reload Nvim Config"}
   {:keys "<leader>x"        :cmd "<cmd>.lua<CR>"                                    :desc "Run Lua on line"}
   {:keys "<leader>x"        :cmd ":lua<CR>"                                         :desc "Run Lua in selection" :mode "v"}
   {:keys "<leader>e"        :cmd "<cmd>NvimTreeFindFile<CR>"                        :desc "Reveal File in Tree"}
   {:keys "T"                :cmd "<cmd>NvimTreeToggle<CR>"                          :desc "Toggle File Tree"}
   {:keys "<BS>"             :cmd "<C-o>"                                            :desc "Goto Previous Checkpoint"}
   {:keys "<Esc>"            :cmd "<cmd>nohlsearch<CR>"                              :desc "Clear Search Highlight"}
   {:keys "<"                :cmd "<gv"                                              :desc "Indent Left" :mode "v"}
   {:keys ">"                :cmd ">gv"                                              :desc "Indent Right" :mode "v"}
   {:keys "<Esc><Esc>"       :cmd "<C-\\><C-n>"                                      :desc "Exit Terminal Mode" :mode "t"}
   {:keys "<C-h>"            :cmd "<C-w>h"                                           :desc "Left Split"}
   {:keys "<C-j>"            :cmd "<C-w>j"                                           :desc "Down Split"}
   {:keys "<C-k>"            :cmd "<C-w>k"                                           :desc "Up Split"}
   {:keys "<C-l>"            :cmd "<C-w>l"                                           :desc "Right Split"}
   {:keys "<leader>vs"       :cmd "<cmd>vsplit<CR>"                                  :desc "Vertical Split"}
   {:keys "<leader>vh"       :cmd "<cmd>split<CR>"                                   :desc "Horizontal Split"}
   {:keys "<leader>vo"       :cmd "<cmd>only<CR>"                                    :desc "Close Other Splits"}
   {:keys "<leader>ve"       :cmd "<C-w>="                                           :desc "Equalize Splits"}
   {:keys "H"                :cmd "<cmd>BufferPrevious<CR>"                          :desc "Previous Buffer"}
   {:keys "L"                :cmd "<cmd>BufferNext<CR>"                              :desc "Next Buffer"}
   {:keys "<leader>bd"       :cmd "<cmd>BufferClose<CR>"                             :desc "Buffer Delete"}
   {:keys "<leader>bo"       :cmd "<cmd>BufferCloseAllButCurrent<CR>"                :desc "Close Other Buffers"}
   {:keys "<leader>bp"       :cmd "<cmd>BufferPin<CR>"                               :desc "Buffer Pin"}
   {:keys "<leader>bj"       :cmd "<cmd>BufferPick<CR>"                              :desc "Jump to Buffer"}
   {:keys "<leader>bb"       :cmd "<cmd>BufferFirst<CR>"                             :desc "First Buffer"}
   {:keys "<leader>bl"       :cmd "<cmd>BufferLast<CR>"                              :desc "Last Buffer"}
   {:keys "<leader>bH"       :cmd "<cmd>BufferMovePrevious<CR>"                      :desc "Move Buffer Left"}
   {:keys "<leader>bL"       :cmd "<cmd>BufferMoveNext<CR>"                          :desc "Move Buffer Right"}
   {:keys "<leader><leader>" :cmd (telescope :find_files)                            :desc "Find Files"}
   {:keys "<leader>sf"       :cmd (telescope :find_files)                            :desc "Find Files"}
   {:keys "<leader>sb"       :cmd (telescope :buffers)                               :desc "Find Buffers"}
   {:keys "<leader>sg"       :cmd (telescope :live_grep)                             :desc "Live Grep"}
   {:keys "<leader>sw"       :cmd (telescope :grep_string)                           :desc "Grep Word Under Cursor"}
   {:keys "<leader>s."       :cmd (telescope :oldfiles)                              :desc "Recent Files"}
   {:keys "<leader>sh"       :cmd (telescope :help_tags)                             :desc "Help Tags"}
   {:keys "<leader>sk"       :cmd (telescope :keymaps)                               :desc "Keymaps"}
   {:keys "<leader>sd"       :cmd (telescope :diagnostics)                           :desc "Diagnostics"}
   {:keys "<leader>ss"       :cmd (telescope :lsp_document_symbols)                  :desc "Document Symbols"}
   {:keys "<leader>sS"       :cmd (telescope :lsp_dynamic_workspace_symbols)         :desc "Workspace Symbols"}
   {:keys "<leader>sr"       :cmd (telescope :resume)                                :desc "Resume Last Search"}
   {:keys "gd"               :cmd (telescope :lsp_definitions)                       :desc "Goto Definition"}
   {:keys "grr"              :cmd (telescope :lsp_references)                        :desc "References"}
   {:keys "gri"              :cmd (telescope :lsp_implementations)                   :desc "Implementations"}
   {:keys "grt"              :cmd (telescope :lsp_type_definitions)                  :desc "Type Definitions"}
   {:keys "<leader>cf"       :cmd vim.lsp.buf.format                                 :desc "Format Buffer"}
   {:keys "<leader>ca"       :cmd vim.lsp.buf.code_action                            :desc "Code Action" :mode ["n" "x"]}
   {:keys "<leader>cr"       :cmd vim.lsp.buf.rename                                 :desc "Rename Symbol"}
   {:keys "<leader>ce"       :cmd vim.diagnostic.open_float                          :desc "Line Diagnostics"}
   {:keys "<leader>ct"       :cmd (require-run :cmdrun :toggle)                      :desc "Toggle Cmdrun Split"}
   {:keys "<leader>cm"       :cmd "<cmd>Mason<CR>"                                   :desc "Mason"}
   {:keys "]h"               :cmd (require-run :gitsigns :nav_hunk "next")           :desc "Next Hunk"}
   {:keys "[h"               :cmd (require-run :gitsigns :nav_hunk "prev")           :desc "Previous Hunk"}
   {:keys "<leader>gs"       :cmd (require-run :gitsigns :stage_hunk)                :desc "Stage Hunk"}
   {:keys "<leader>gr"       :cmd (require-run :gitsigns :reset_hunk)                :desc "Reset Hunk"}
   {:keys "<leader>gp"       :cmd (require-run :gitsigns :preview_hunk)              :desc "Preview Hunk"}
   {:keys "<leader>gS"       :cmd (require-run :gitsigns :stage_buffer)              :desc "Stage Buffer"}
   {:keys "<leader>gR"       :cmd (require-run :gitsigns :reset_buffer)              :desc "Reset Buffer"}
   {:keys "<leader>gb"       :cmd (require-run :gitsigns :blame_line {:full true})   :desc "Blame Line"}
   {:keys "<leader>gB"       :cmd (require-run :gitsigns :blame)                     :desc "Blame Buffer"}
   {:keys "<leader>gd"       :cmd (require-run :gitsigns :diffthis)                  :desc "Diff Against Index"}
   {:keys "<leader>gf"       :cmd (telescope :git_status)                            :desc "Changed Files"}
   {:keys "<leader>gc"       :cmd (telescope :git_commits)                           :desc "Commits"}
   {:keys "<leader>zb"       :cmd (require-run :cmdrun :run ["zig" "build"])         :desc "Zig Build"}
   {:keys "<leader>zr"       :cmd (require-run :cmdrun :run ["zig" "build" "run"])   :desc "Zig Build Run"}
   {:keys "<leader>zt"       :cmd (require-run :cmdrun :run ["zig" "build" "test"])  :desc "Zig Build Test"}
   {:keys "<leader>zl"       :cmd (require-run :cmdrun :rerun)                       :desc "Rerun Last Command"}
   {:keys "<leader>zs"       :cmd (require-run :cmdrun :stop)                        :desc "Stop Running Command"}
   {:keys "<leader>sq"       :cmd (telescope :quickfix)                              :desc "Quickfix List"}
   {:keys "<leader>dv"       :cmd (require-run :docview :toggle)                     :desc "Toggle DocView"}
   {:keys "<leader>dp"       :cmd (require-run :docview :pin_current)                :desc "Pin Current Symbol"}
   {:keys "<leader>du"       :cmd (require-run :docview :unpin_current)              :desc "Unpin Current Symbol"}
   {:keys "<leader>dc"       :cmd (require-run :docview :clear_pinned)               :desc "Clear Pinned Symbols"}
   {:keys "<leader>dz"       :cmd "<Plug>Zeavim"                                     :desc "Zeal Word Under Cursor" :remap true}
   {:keys "<leader>dz"       :cmd "<Plug>ZVVisSelection"                             :desc "Zeal Selection" :mode "x" :remap true}
   {:keys "<leader>dZ"       :cmd "<Plug>ZVKeyDocset"                                :desc "Zeal With Docset" :remap true}
   {:keys "<leader>tw"       :cmd (toggle-window-option :wrap)                       :desc "Toggle Wrap"}
   {:keys "<leader>tn"       :cmd (toggle-window-option :relativenumber)             :desc "Toggle Relative Numbers"}
   {:keys "<leader>ti"       :cmd toggle-inlay-hints                                 :desc "Toggle Inlay Hints"}
   {:keys "<leader>td"       :cmd toggle-diagnostics                                 :desc "Toggle Diagnostics"}
   {:keys "<leader>tb"       :cmd (require-run :gitsigns :toggle_current_line_blame) :desc "Toggle Line Blame"}])

(setup-which-key-groups
  [{1 "<leader>b" :group "Buffer"}
   {1 "<leader>c" :group "Code"}
   {1 "<leader>d" :group "Docs"}
   {1 "<leader>g" :group "Git"}
   {1 "<leader>s" :group "Search"}
   {1 "<leader>t" :group "Toggle"}
   {1 "<leader>v" :group "View"}
   {1 "<leader>z" :group "Zig"}])

;; ============================== ;;
;; ====    LSP and Other     ==== ;;
;; ============================== ;;

(vim.lsp.enable ["lua_ls" "zls" "clangd" "fennel_ls"])
(on-mason-install "tree-sitter-cli" #(install-treesitter-parsers treesitter-parsers))
(ensure-mason-packages mason-packages)
(install-treesitter-parsers treesitter-parsers)

(vim.api.nvim_create_autocmd :FileType
  {:group (vim.api.nvim_create_augroup :treesitter-start {:clear true})
   :callback (fn [ev] (pcall vim.treesitter.start ev.buf) nil)})
(vim.cmd "colorscheme shibumi")
(vim.cmd ":hi statusline guibg=NONE")
(vim.cmd "set completeopt+=noselect")

{} 
