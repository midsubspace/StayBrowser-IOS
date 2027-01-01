// Lightweight JS contract checks; not a WebKit or UIKit device test.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync("StayBrowser/ClipboardMenuPrototype.swift", "utf8");
const script = source.match(/private static let script = """\n([\s\S]*?)\n    """/)[1].replace(/\\\\/g, "\\");
class Element {
    getRootNode() { return document; }
    matches() { return !!this.disabled; }
    getAttribute(k) { return this.attrs[k]; }
    closest() { return this.form ?? null; }
    querySelector() { return this.nested ?? null; }
}
class Field extends Element {
    constructor(type = "text") {
        super();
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
class Editor extends Element {
    constructor() {
        super();
        Object.assign(this, {contentEditable:"plaintext-only", isContentEditable:true,
            isConnected:true, attrs:{"aria-label":"Message"}, innerText:"abc", innerHTML:"abc", node:{}});
        this.range={startContainer:this.node,endContainer:this.node,startOffset:1,endOffset:2,collapsed:false};
        this.selection={rangeCount:1, anchorNode:this.node,focusNode:this.node,anchorOffset:1,focusOffset:2,
            getRangeAt:()=>this.range,toString:()=>this.innerText.slice(this.range.startOffset,this.range.endOffset)};
    }
    contains(node) { return node === this || node === this.node; }
}
const document = {activeElement:null, hasFocus:()=>true, visibilityState:"visible",
    getSelection(){ return this.activeElement?.selection ?? null; },
    execCommand(command, ui, text) {
        assert.equal(command,"insertText"); assert.equal(ui,false);
        const e=this.activeElement;
        if(e.reject) return false;
        const r=e.range;
        e.innerText=e.innerText.slice(0,r.startOffset)+text+e.innerText.slice(r.endOffset);
        e.innerHTML=e.innerText;
        return true;
    }
};
const ctx = vm.createContext({document, HTMLElement:Element, HTMLInputElement:Input, HTMLTextAreaElement:Area, InputEvent:class { constructor(name){this.name=name;} }, setTimeout:()=>{}});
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
// Y/N-style explicitly plaintext-only chat composer.
function editor() { return document.activeElement = new Editor(); }
let ed=editor();
assert.equal(run("probe"),"selection-multiline"); assert.equal(run("insert","🌈\n<literal>"),"ok"); assert.equal(ed.innerText,"a🌈\n<literal>c");
ed=editor(); assert.equal(run("probe"),"selection-multiline"); assert.equal(run("save"),"saved:b");
ed=editor(); ed.range.endOffset=1; ed.range.collapsed=true; ed.selection.focusOffset=1;
assert.equal(run("probe"),"caret-multiline"); assert.equal(run("insert","Hi\nthere"),"ok"); assert.equal(ed.innerText,"aHi\ntherebc");
ed=editor(); run("probe"); ed.range.startOffset=0; assert.equal(run("insert","X"),"blocked");
ed=editor(); run("probe"); ed.innerText="changed"; assert.equal(run("save"),"blocked");
ed=editor(); run("probe"); ed.innerHTML="<div>abc</div>"; assert.equal(run("insert","X"),"blocked");
ed=editor(); run("probe"); ed.selection.anchorOffset=0; assert.equal(run("copy"),"blocked");
ed=editor(); run("probe"); const former=ed; ed=editor(); assert.equal(run("insert","X"),"blocked"); assert.equal(former.innerText,"abc");
ed=editor(); ed.range.startContainer={}; assert.equal(run("probe"),"blocked");
ed=editor(); ed.selection.rangeCount=2; assert.equal(run("probe"),"blocked");
ed=editor(); ed.contentEditable="true"; assert.equal(run("probe"),"blocked");
ed=editor(); ed.attrs["aria-label"]="Password"; assert.equal(run("probe"),"blocked");
ed=editor(); ed.attrs["aria-readonly"]="true"; assert.equal(run("probe"),"blocked");
ed=editor(); ed.attrs.inputmode="pin"; assert.equal(run("probe"),"blocked");
ed=editor(); ed.form={querySelector:()=>({})}; assert.equal(run("probe"),"blocked");
ed=editor(); ed.parentElement={isContentEditable:true}; assert.equal(run("probe"),"blocked");
ed=editor(); ed.nested={}; assert.equal(run("probe"),"blocked");
ed=editor(); ed.reject=true; run("probe"); assert.equal(run("insert","X"),"blocked"); assert.equal(ed.innerText,"abc");
ed=editor(); run("probe"); assert.equal(run("copy"),"ok"); assert.equal(ed.innerText,"abc");
ed=editor(); run("probe"); document.hasFocus=()=>false; assert.equal(run("insert","X"),"blocked"); document.hasFocus=()=>true;
console.log("Clipboard prototype JavaScript contract checks passed.");
