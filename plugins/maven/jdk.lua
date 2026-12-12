-- JDK selection: builds a POSIX shell snippet that exports JAVA_HOME before Maven runs.
--
-- Version managers such as asdf and mise switch JAVA_HOME from a prompt hook, which
-- never fires for `shell -c "mvn ..."`. Each strategy asks the manager directly, from
-- the project directory, so the project's .tool-versions / .mise.toml / .sdkmanrc /
-- .java-version is honoured. The first strategy that yields an existing directory wins;
-- if none does, the inherited JAVA_HOME (if any) is left alone.
local M = {}

M.STRATEGIES = {
  mise   = 'command -v mise >/dev/null 2>&1 && J="$(mise where java 2>/dev/null)"',
  asdf   = 'command -v asdf >/dev/null 2>&1 && J="$(asdf where java 2>/dev/null)"',
  sdkman = '[ -n "$SDKMAN_DIR" ] && { [ -f .sdkmanrc ] && sdk env >/dev/null 2>&1;'
        .. ' J="${JAVA_HOME:-$SDKMAN_DIR/candidates/java/current}"; }',
  jenv   = 'command -v jenv >/dev/null 2>&1 && J="$(jenv javahome 2>/dev/null)"',
  -- macOS only. Not part of "auto" because it ignores per-project version files.
  java_home = '[ -x /usr/libexec/java_home ] && J="$(/usr/libexec/java_home %s 2>/dev/null)"',
}

M.AUTO = { "mise", "asdf", "sdkman", "jenv" }

-- jdk: "auto" | strategy name | list of names | false (leave JAVA_HOME alone).
-- java_version: passed to java_home as -v, e.g. "21".
function M.snippet(jdk, java_version)
  if jdk == false or jdk == "none" then return "" end
  local names = jdk == nil and M.AUTO or jdk == "auto" and M.AUTO
             or type(jdk) == "string" and { jdk } or jdk
  local out = { 'J=""' }
  for _, name in ipairs(names) do
    local s = M.STRATEGIES[name]
    if not s then error("maven: unknown jdk strategy " .. tostring(name), 0) end
    if name == "java_home" then
      s = s:format(java_version and ("-v " .. java_version) or "")
    end
    out[#out + 1] = '[ -n "$J" ] || { ' .. s .. '; [ -d "$J" ] || J=""; }'
  end
  out[#out + 1] = '[ -n "$J" ] && export JAVA_HOME="$J" JDK_HOME="$J"'
  return table.concat(out, "; ") .. "; "
end

return M
