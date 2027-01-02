-- Entry point for the Amber plugin manager: sets up every plugin in plugins/ from one spec.
--   { "dimasorik/java-dev-rex-plugins", opts = { maven = { key = false }, docker = false } }
local M = {}

function M.setup(opts, ctx)
  -- Amber resolves only this module's own namespace, so add plugins/ to the path.
  local dir = ctx.dir .. "/plugins"
  package.path = dir .. "/?.lua;" .. dir .. "/?/init.lua;" .. package.path
  for _, name in ipairs{ "maven", "gradle", "docker", "tabs", "tests" } do
    if opts[name] ~= false then require(name).setup(opts[name]) end
  end
end

return M
