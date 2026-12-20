local H = require("helper")
local T = {}

local POM = [[
<project>
  <!-- <artifactId>commented-out</artifactId> -->
  <parent><groupId>org.example</groupId><artifactId>parent-pom</artifactId></parent>
  <artifactId>shop</artifactId>
  <name>Shop</name>
  <packaging>pom</packaging>
  <modules><module>api</module><module> web </module></modules>
  <dependencies><dependency><artifactId>not-me</artifactId></dependency></dependencies>
</project>
]]

T["pom.parse reads top-level coordinates and the parent's groupId"] = function()
  H.fake_rex(); H.fresh("maven.pom")
  local pom = require("maven.pom")
  local d = H.tempdir()
  H.write(d .. "/pom.xml", POM)
  local p = pom.parse(d .. "/pom.xml")
  H.eq(p.artifactId, "shop", "artifactId")
  H.eq(p.groupId, "org.example", "groupId from parent")
  H.eq(p.name, "Shop", "name")
  H.eq(p.packaging, "pom", "packaging")
  H.eq(table.concat(p.modules, ","), "api,web", "modules")
  H.eq(pom.parse(d .. "/missing.xml"), nil, "missing file")
end

T["pom.find_up stops at the git root"] = function()
  H.fake_rex(); H.fresh("maven.pom")
  local pom = require("maven.pom")
  local d = H.tempdir()
  H.write(d .. "/mvnw", "")                       -- outside the repository: must be ignored
  H.write(d .. "/repo/.git/HEAD", "")
  H.write(d .. "/repo/svc/src/x", "")
  H.eq(pom.find_up(d .. "/repo/svc/src", "mvnw"), nil, "mvnw above the git root")
  H.write(d .. "/repo/mvnw", "")
  H.eq(pom.find_up(d .. "/repo/svc/src", "mvnw"), d .. "/repo/mvnw", "mvnw at the git root")
end

T["pom.find_projects finds projects below, else the enclosing one"] = function()
  H.fake_rex(); H.fresh("maven.pom")
  local pom = require("maven.pom")
  local d = H.tempdir()
  H.write(d .. "/a/pom.xml", "<project><artifactId>a</artifactId></project>")
  H.write(d .. "/b/pom.xml", "<project><artifactId>b</artifactId></project>")
  H.write(d .. "/b/target/pom.xml", "<project><artifactId>built</artifactId></project>")
  local found = pom.find_projects(d)
  H.eq(#found, 2, "projects found")
  H.eq(found[1].artifactId .. found[2].artifactId, "ab", "sorted by folder, target/ skipped")
  H.write(d .. "/a/src/main/x", "")
  local up = pom.find_projects(d .. "/a/src/main")
  H.eq(#up == 1 and up[1].artifactId, "a", "enclosing project")
end

T["jdk.snippet builds valid shell for every strategy"] = function()
  H.fresh("maven.jdk")
  local jdk = require("maven.jdk")
  H.eq(jdk.snippet(false), "", "jdk = false")
  for _, choice in ipairs{ "auto", "mise", "asdf", "sdkman", "jenv", "java_home", { "mise", "sdkman" } } do
    local s = jdk.snippet(choice, "21")
    H.eq(H.valid_sh(s .. "true"), true, "valid shell for " .. tostring(choice))
  end
  H.has(jdk.snippet("java_home", "21"), "java_home -v 21", "java version")
  local ok, err = pcall(jdk.snippet, "nope")
  H.eq(ok, false, "unknown strategy fails")
  H.has(err, "unknown jdk strategy nope")
end

T["maven runs the goal with ./mvnw in a split labelled after the project"] = function()
  local r = H.fake_rex(); H.fresh("maven", "maven.pom", "maven.jdk")
  local d = H.tempdir()
  H.write(d .. "/.git/HEAD", "")
  H.write(d .. "/mvnw", "")
  H.write(d .. "/pom.xml", "<project><artifactId>shop</artifactId></project>")
  require("maven").setup()
  H.eq(r.binds["alt+cmd+m"], "mvn_build", "default key")
  local res = r.actions.mvn_build.run({ block_id = "me" }, { dir = d, project = "shop", goal = "test" })
  H.eq(res.command, "'" .. d .. "/mvnw' test", "command")
  local split = r.splits[1]
  H.eq(split.block_id, "me", "split next to the focused pane")
  H.eq(split.layout.options.cwd, d, "runs in the project folder")
  local script = split.layout.options.command[#split.layout.options.command]
  H.has(script, "[mvn-exit=$s]", "exit marker")
  H.eq(H.valid_sh(script), true, "valid shell")
  H.eq(r.labels["block-1"], "shop-mvn", "pane label")
end

T["maven setup can skip the key and keep the pane open"] = function()
  local r = H.fake_rex(); H.fresh("maven", "maven.pom", "maven.jdk")
  local m = require("maven").setup{ key = false }
  H.eq(next(r.binds), nil, "no key bound")
  local script, keep = m.script({ jdk = false, close_after = false }, "command mvn", "verify")
  H.eq(keep, true, "keep")
  H.eq(script:find("sleep", 1, true), nil, "no auto-close")
end

T["maven and gradle offer a Spring Boot run preset"] = function()
  H.fake_rex(); H.fresh("maven", "gradle", "maven.pom", "maven.jdk")
  local ids = function(list) local t = {}; for _, x in ipairs(list) do t[#t + 1] = x.id end; return table.concat(t, ",") end
  H.has(ids(require("maven").defaults.goals), "spring-boot:run", "maven goal")
  H.has(ids(require("gradle").defaults.tasks), "bootRun", "gradle task")
end

return T
