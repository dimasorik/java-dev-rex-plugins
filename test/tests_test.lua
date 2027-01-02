local H = require("helper")
local T = {}

-- Surefire report of a Java module: one pass, one assertion failure, one error.
local SUREFIRE = [=[<?xml version="1.0" encoding="UTF-8"?>
<testsuite name="com.shop.OrderServiceTest" tests="3" failures="1" errors="1">
  <testcase name="creates" classname="com.shop.OrderServiceTest" time="0.01"/>
  <testcase name="refund" classname="com.shop.OrderServiceTest" time="0.02">
    <failure message="expected: &lt;10&gt; but was: &lt;0&gt;" type="org.opentest4j.AssertionFailedError">org.opentest4j.AssertionFailedError: expected: &lt;10&gt; but was: &lt;0&gt;
	at org.junit.jupiter.api.AssertionUtils.fail(AssertionUtils.java:151)
	at org.junit.jupiter.api.Assertions.assertEquals(Assertions.java:150)
	at com.shop.OrderServiceTest.refund(OrderServiceTest.java:42)
	at java.base/java.lang.reflect.Method.invoke(Method.java:580)
</failure>
  </testcase>
  <testcase name="cancel" classname="com.shop.OrderServiceTest" time="0.01">
    <error message="boom" type="java.lang.IllegalStateException"><![CDATA[java.lang.IllegalStateException: boom
	at com.shop.OrderService.cancel(OrderService.java:17)
	at com.shop.OrderServiceTest.cancel(OrderServiceTest.java:55)
]]></error>
  </testcase>
</testsuite>]=]

-- Gradle report of a Kotlin module: backticked test name, app// frames, a lambda frame.
local GRADLE = [[<?xml version="1.0" encoding="UTF-8"?>
<testsuite name="com.shop.api.PriceTest" tests="1" failures="1">
  <testcase name="discount is applied()" classname="com.shop.api.PriceTest" time="0.1">
    <failure message="java.lang.AssertionError: 90 != 100" type="java.lang.AssertionError">java.lang.AssertionError: 90 != 100
	at app//kotlin.test.AssertionsKt.assertEquals(Assertions.kt:63)
	at app//com.shop.api.PriceTest$discount is applied$1.invoke(PriceTests.kt:21)
	at app//com.shop.api.PriceTest.discount is applied(PriceTests.kt:19)
</failure>
  </testcase>
</testsuite>]]

local function project()
  local d = H.tempdir()
  H.write(d .. "/.git/HEAD", "")
  H.write(d .. "/orders/src/test/java/com/shop/OrderServiceTest.java", "")
  H.write(d .. "/orders/target/surefire-reports/TEST-com.shop.OrderServiceTest.xml", SUREFIRE)
  H.write(d .. "/api/src/test/kotlin/PriceTests.kt", "")      -- Kotlin file outside its package folder
  H.write(d .. "/api/build/test-results/test/TEST-com.shop.api.PriceTest.xml", GRADLE)
  return d
end

T["tests parses failures and errors, skips passes, finds the test's own frame"] = function()
  H.fake_rex(); H.fresh("tests", "maven.pom")
  local t = require("tests").parse(SUREFIRE)
  H.eq(#t, 2, "failure + error")
  H.eq(t[1].name, "refund"); H.eq(t[1].kind, "failure")
  H.eq(t[1].message, "expected: <10> but was: <0>", "entities decoded")
  H.eq(t[1].file, "OrderServiceTest.java"); H.eq(t[1].line, 42, "test frame, not JUnit's")
  H.eq(t[2].kind, "error"); H.eq(t[2].line, 55, "test frame, not the code under test")
  local k = require("tests").parse(GRADLE)[1]
  H.eq(k.file, "PriceTests.kt"); H.eq(k.line, 21, "innermost frame: the lambda, app// stripped")
end

T["tests picks a failure and opens $EDITOR at the line in a focused split"] = function()
  local r = H.fake_rex(); H.fresh("tests", "maven.pom")
  local d = project()
  require("tests").setup()
  H.eq(r.binds["alt+cmd+f"], "test_failures", "default key")
  local chosen
  r.ui.pick = function(spec) r.picks[#r.picks + 1] = spec; chosen = spec; return "3" end
  local res = r.actions.test_failures.run({ block_id = "me" }, { dir = d .. "/orders/src" })
  H.eq(#chosen.items, 3, "failures from both modules")
  H.eq(chosen.items[1].title, "PriceTest › discount is applied()")
  H.eq(res.file, d .. "/orders/src/test/java/com/shop/OrderServiceTest.java", "by package path")
  H.eq(res.line, 55)
  local split = r.splits[1]
  H.eq(split.focus, true, "editor gets focus")
  local script = split.layout.options.command[#split.layout.options.command]
  H.has(script, "${VISUAL:-${EDITOR:-nano}} +55 '" .. res.file .. "'")
  H.eq(H.valid_sh(script), true, "valid shell")
  H.eq(r.labels["block-1"], "OrderServiceTest.java-edit", "pane label")
end

T["tests finds a Kotlin file by name and runs a custom editor in the background"] = function()
  local r = H.fake_rex(); H.fresh("tests", "maven.pom")
  local d = project()
  require("tests").setup{ key = false, shell = "/bin/sh", shell_args = { "-c" },
                          editor = { "sh", "-c", "echo {line} > {file}.opened" }, editor_pane = false }
  H.eq(next(r.binds), nil, "no key bound")
  local res = r.actions.test_failures.run({ block_id = "me" }, { dir = d, test = "discount" })
  H.eq(res.file, d .. "/api/src/test/kotlin/PriceTests.kt")
  H.eq(#r.splits, 0, "no pane")
  local f = assert(io.open(res.file .. ".opened")); H.eq(f:read("*l"), "21", "editor got the line"); f:close()
end

T["tests outside git searches from the outermost build file above the pane"] = function()
  H.fake_rex(); H.fresh("tests", "maven.pom")
  local d = H.tempdir()
  H.write(d .. "/shop/pom.xml", "")
  H.write(d .. "/shop/orders/pom.xml", "")
  H.write(d .. "/shop/orders/src/main/java/x", "")
  H.eq(require("tests").root(d .. "/shop/orders/src/main/java"), d .. "/shop", "outermost pom")
  H.eq(require("tests").root(d), d, "no build file: the pane's folder")
end

T["tests without failures"] = function()
  local r = H.fake_rex(); H.fresh("tests", "maven.pom")
  local d = H.tempdir()
  H.write(d .. "/.git/HEAD", "")
  require("tests").setup()
  local ok, err = pcall(r.actions.test_failures.run, { block_id = "me" }, { dir = d })
  H.eq(ok, false); H.has(err, "no failed tests")
end

return T
