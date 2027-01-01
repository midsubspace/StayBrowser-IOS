// Mock DOM stylesheet lifecycle contract; actual WKWebView needs device testing.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const script = fs.readFileSync("StayBrowser/WebsiteFonts.swift", "utf8").match(/static let installAppearanceCSS = """\n([\s\S]*?)\n        """/)[1];
const original = { website: true };
const nodes = new Map();
const document = {
  documentElement: {},
  adoptedStyleSheets: [original],
  getElementById: key => nodes.get(key),
  createElement: () => ({ remove(){ nodes.delete(this.id); } }),
  head: { appendChild(node){ nodes.set(node.id,node); } }
};
class CSSStyleSheet {
  replaceSync(css) { this.css = css; }
}
const context = vm.createContext({document,CSSStyleSheet});
function install(key,css) {
  Object.assign(context,{key,css});
  vm.runInContext("(function(){"+script+"})()",context);
}
install("font","p{font-size:20.4px}");
install("dark","body{color:white}");
assert.equal(document.adoptedStyleSheets.length,3);
install("font","p{font-size:17px}");
assert.equal(document.adoptedStyleSheets.length,3);
assert.equal(document.adoptedStyleSheets.filter(s=>s.css?.includes("font-size"))[0].css,"p{font-size:17px}");
install("dark","");
assert.equal(document.adoptedStyleSheets.length,2);
assert.equal(document.adoptedStyleSheets[0],original);
install("font","");
assert.equal(document.adoptedStyleSheets.length,1);
context.CSSStyleSheet=class { replaceSync(){throw Error("unavailable");} };
install("font","p{color:blue}");
assert.equal(nodes.get("font").textContent,"p{color:blue}");
install("font","");
assert.equal(nodes.has("font"),false);
console.log("Website appearance stylesheet lifecycle checks passed.");
