local H = require("helper")
local T = {}

T["gradle runs the task with ./gradlew from a subproject, in a labelled split"] = function()
  local r = H.fake_rex(); H.fresh("gradle", "maven.pom", "maven.jdk")
  local d = H.tempdir()
  H.write(d .. "/.git/HEAD", "")
  H.write(d .. "/gradlew", "")
  H.write(d .. "/settings.gradle.kts", "")
  H.write(d .. "/api/build.gradle.kts", "")
  H.write(d .. "/api/src/main/kotlin/x", "")
  require("gradle").setup()
  H.eq(r.binds["alt+cmd+g"], "gradle_run", "default key")
  local res = r.actions.gradle_run.run({ block_id = "me" }, { dir = d .. "/api/src/main/kotlin", task = "test" })
  H.eq(res.command, "'" .. d .. "/gradlew' test", "wrapper from the root")
  local split = r.splits[1]
  H.eq(split.layout.options.cwd, d .. "/api", "runs in the subproject")
  local script = split.layout.options.command[#split.layout.options.command]
  H.has(script, "[gradle-exit=$s]", "exit marker")
  H.eq(H.valid_sh(script), true, "valid shell")
  H.eq(r.labels["block-1"], "api-gradle", "pane label")
end

T["gradle finds projects below the pane and stops at the git root"] = function()
  H.fake_rex(); H.fresh("gradle", "maven.pom", "maven.jdk")
  local g = require("gradle")
  local d = H.tempdir()
  H.write(d .. "/build.gradle", "")                -- outside the repository: must be ignored
  H.write(d .. "/work/.git/HEAD", "")
  H.write(d .. "/work/b/build.gradle", "")
  H.write(d .. "/work/a/build.gradle.kts", "")
  H.write(d .. "/work/a/build/tmp/build.gradle", "")
  local found = g.find_projects(d .. "/work")
  H.eq(table.concat(found, ","), d .. "/work/a," .. d .. "/work/b", "sorted, build/ skipped")
end

T["gradle without a wrapper or build file"] = function()
  local r = H.fake_rex(); H.fresh("gradle", "maven.pom", "maven.jdk")
  local d = H.tempdir()
  H.write(d .. "/.git/HEAD", "")
  require("gradle").setup{ key = false }
  H.eq(next(r.binds), nil, "no key bound")
  local ok, err = pcall(r.actions.gradle_run.run, { block_id = "me" }, { dir = d, task = "build" })
  H.eq(ok, false, "no project fails")
  H.has(err, "no Gradle build file")
  H.write(d .. "/build.gradle", "")
  local res = r.actions.gradle_run.run({ block_id = "me" }, { dir = d, task = "build" })
  H.eq(res.command, "command gradle build", "plain gradle")
end

return T
