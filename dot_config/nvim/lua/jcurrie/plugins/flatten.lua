-- Files opened from nvim's :terminal (git commit, $EDITOR, `nvim foo`) open in
-- this nvim instead of a nested one; blocking commands wait for the buffer to close.
return {
  "willothy/flatten.nvim",
  lazy = false,
  priority = 1001,
  opts = {},
}
