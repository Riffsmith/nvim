-- Git status signs for mini.files
-- Shows M/A/D/R/?? in the sign column next to each entry.

local ns = vim.api.nvim_create_namespace("MiniFilesGit")
local cache = {} -- git_root -> { path -> status_code }
local pending = {} -- git_root -> list of callbacks waiting on an in-flight fetch

vim.api.nvim_set_hl(0, "MiniFilesGitModified", { link = "DiagnosticWarn", default = true })
vim.api.nvim_set_hl(0, "MiniFilesGitAdded", { link = "DiagnosticOk", default = true })
vim.api.nvim_set_hl(0, "MiniFilesGitUntracked", { link = "Comment", default = true })
vim.api.nvim_set_hl(0, "MiniFilesGitDeleted", { link = "DiagnosticError", default = true })
vim.api.nvim_set_hl(0, "MiniFilesGitRenamed", { link = "DiagnosticInfo", default = true })

local function find_git_root(path)
  local git_dir = vim.fs.find(".git", { path = vim.fs.dirname(path), upward = true })[1]
  return git_dir and vim.fs.dirname(git_dir) or nil
end

local function parse_status(output, root)
  local map = {}
  for line in output:gmatch("[^\n]+") do
    local code = line:sub(1, 2)
    local rel = line:sub(4)
    local arrow = rel:find(" %-> ")
    if arrow then rel = rel:sub(arrow + 4) end
    map[root .. "/" .. rel] = code
  end
  return map
end

local function sign_for(code)
  local staged, unstaged = code:sub(1, 1), code:sub(2, 2)
  local c = unstaged ~= " " and unstaged or staged
  if c == "?" then return "??", "MiniFilesGitUntracked" end
  if c == "A" then return "A", "MiniFilesGitAdded" end
  if c == "D" then return "D", "MiniFilesGitDeleted" end
  if c == "R" then return "R", "MiniFilesGitRenamed" end
  if c == "M" then return "M", "MiniFilesGitModified" end
  return nil, nil
end

local function refresh_git(root, callback)
  if pending[root] then
    table.insert(pending[root], callback)
    return
  end
  pending[root] = { callback }

  vim.system({ "git", "-C", root, "status", "--porcelain" }, { text = true }, function(obj)
    vim.schedule(function()
      local map = obj.code == 0 and parse_status(obj.stdout, root) or {}
      local callbacks = pending[root]
      pending[root] = nil
      for _, cb in ipairs(callbacks) do cb(map) end
    end)
  end)
end

local function render(buf_id, map)
  vim.api.nvim_buf_clear_namespace(buf_id, ns, 0, -1)
  local n = vim.api.nvim_buf_line_count(buf_id)
  for line = 1, n do
    local ok, entry = pcall(MiniFiles.get_fs_entry, buf_id, line)
    if ok and entry then
      local code = map[entry.path]
      if code then
        local sign, group = sign_for(code)
        if sign then
          vim.api.nvim_buf_set_extmark(buf_id, ns, line - 1, 0, {
            sign_text = sign:sub(1, 2),
            sign_hl_group = group,
            priority = 100,
          })
        end
      end
    end
  end
end

vim.api.nvim_create_autocmd("User", {
  pattern = "MiniFilesBufferUpdate",
  callback = function(args)
    local buf_id = args.data.buf_id
    local ok, entry = pcall(MiniFiles.get_fs_entry, buf_id, 1)
    local dir = (ok and entry) and vim.fs.dirname(entry.path) or vim.fn.getcwd()
    local root = find_git_root(dir)
    if not root then return end

    -- paint stale data immediately, then refresh
    if cache[root] then render(buf_id, cache[root]) end

    refresh_git(root, function(map)
      cache[root] = map
      if vim.api.nvim_buf_is_valid(buf_id) then render(buf_id, map) end
    end)
  end,
})

vim.api.nvim_create_autocmd("User", {
  pattern = "MiniFilesExplorerClose",
  callback = function()
    cache = {}
  end,
})
