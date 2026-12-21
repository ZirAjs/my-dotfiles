return {
  {
    "nvim-mini/mini.files",
    lazy = false,
    keys = {
      {
        "-",
        function()
          local files = require("mini.files")
          local path = vim.api.nvim_buf_get_name(0)
          if vim.bo.buftype ~= "" or path == "" then
            files.open(nil, false)
            return
          end

          if not vim.uv.fs_stat(path) then
            path = vim.fs.dirname(path)
            if vim.fn.isdirectory(path) == 0 then
              path = nil
            end
          end

          files.open(path, false)
        end,
        desc = "Open parent directory",
      },
    },
    opts = {
      mappings = {
        go_in_plus = "<CR>",
      },
    },
  },
}
