// Lightweight JS contract checks; not a WebKit or UIKit device test.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync("StayBrowser/ClipboardMenuPrototype.swift", "utf8");
const script = source.match(/private static let script = """\n([\s\S]*?)\n    """/)[1].replace(/\\\\/g, "\\");
class Field {
    constructor(type = "text") {
        Object.assign(this, {type, value:"abc", selectionStart:1, selectionEnd:2, isConnected:true, readOnly:false, maxLength:-1, form:null, attrs:{}});
    }
    getRootNode() { return document; }
    matches() { return !!this.disabled; }
    getAttribute(k) { return this.attrs[k]; }
    dispatchEvent(e) { return !(this.cancel && e.name === "beforeinput"); }
    setRangeText(t, a, b) { this.value = this.value.slice(0,a) + t + this.value.slice(b); this.selectionStart = this.selectionEnd = a+t.length; }
}
class Input extends Field {}
class Area extends Field {}
const document = {activeElement:null, hasFocus:()=>true, visibilityState:"visible"};
const ctx = vm.createContext({document, HTMLInputElement:Input, HTMLTextAreaElement:Area, InputEvent:class { constructor(name){this.name=name;} }, setTimeout:()=>{}});
function run(operation, payload="", token="test") {
    Object.assign(ctx,{operation,payload,token});
    return vm.runInContext("(function(){"+script+"})()",ctx);
}
function field(type) { return document.activeElement = new Input(type); }
let f=field("text");
assert.equal(run("probe"),"selection"); assert.equal(run("insert","🌈"),"ok"); assert.equal(f.value,"a🌈c");
f=field("text"); assert.equal(run("probe"),"selection"); assert.equal(run("save"),"saved:b");
f=field("password"); assert.equal(run("probe"),"blocked"); assert.equal(run("save"),"blocked"); assert.equal(f.value,"abc");
f=field("text"); f.attrs.autocomplete="one-time-code"; assert.equal(run("probe"),"blocked");
f=field("text"); run("probe"); f.type="password"; assert.equal(run("insert","X"),"blocked"); assert.equal(f.value,"abc");
f=field("text"); run("probe"); f.selectionStart=0; assert.equal(run("insert","X"),"blocked");
f=field("text"); run("probe"); const old=f; f=field("text"); assert.equal(run("insert","X"),"blocked"); assert.equal(old.value,"abc");
f=field("text"); run("probe"); f.value="changed"; assert.equal(run("save"),"blocked");
f=field("text"); run("probe"); assert.equal(run("insert","a\nb"),"blocked");
f=field("text"); run("probe"); f.cancel=true; assert.equal(run("insert","X"),"blocked");
f=field("text"); run("probe"); assert.equal(run("copy"),"ok"); assert.equal(f.value,"abc");
f=document.activeElement=new Area(); assert.equal(run("probe"),"selection-multiline"); assert.equal(run("insert","a\nb"),"ok");
// Caret-only menus must remain usable even without a selection.
f=field("text"); f.selectionStart=1; f.selectionEnd=1;
assert.equal(run("probe"),"caret"); assert.equal(run("insert","X"),"ok"); assert.equal(f.value,"aXbc");
f=field("text"); f.selectionStart=1; f.selectionEnd=1;
assert.equal(run("probe"),"caret"); assert.equal(run("manage"),"ok"); assert.equal(f.value,"abc");
f=field("text"); f.selectionStart=1; f.selectionEnd=1;
assert.equal(run("probe"),"caret"); assert.equal(run("save"),"blocked");
f=field("password"); assert.equal(run("probe"),"blocked"); assert.equal(run("manage"),"blocked");
f=field("text"); run("probe"); f.disabled=true; assert.equal(run("manage"),"blocked");
console.log("Clipboard prototype JavaScript contract checks passed.");
