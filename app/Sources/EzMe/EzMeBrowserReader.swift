// EzMeBrowserReader.swift
// Read: the words and pictures of an article on a calm sheet, without the rest of the page. Listen: KeyDo reads it aloud.
// It is laid over the page and taken away again; the page itself is not changed. Everything happens in the page on this Mac.
import SwiftUI
import WebKit

@MainActor enum KDReader {
    static func turn(_ web: WKWebView?) {
        guard let web else { return }
        web.evaluateJavaScript("(" + script + ")('show')") { found, _ in
            if (found as? String) == "none" { PillCenter.shared.say("This page has no article to read") }
        }
    }
    static func listen(_ web: WKWebView?) {
        if KDVoiceOut.shared.speaking { KDVoiceOut.shared.stop(); return }
        guard let web else { return }
        web.evaluateJavaScript("(" + script + ")('words')") { found, _ in
            guard let words = found as? String, words.count > 80 else { PillCenter.shared.say("This page has no article to read"); return }
            PillCenter.shared.offer("Reading it to you", "Stop", stay: 8) { KDVoiceOut.shared.stop() }
            Task { await KDVoiceOut.shared.say(words) }
        }
    }

    static let script = #"""
    function(mode){
      var ID='kd-reader', old=document.getElementById(ID);
      if(mode==='show'&&old){old.remove();document.documentElement.style.overflow=old.dataset.was||'';return 'off';}
      // The part of the page with the most running text and the fewest links.
      var score=new Map();
      document.querySelectorAll('p,blockquote,pre,li').forEach(function(p){
        if(p.closest('nav,footer,aside,header,form,[role=navigation],[aria-hidden=true],#'+ID))return;
        var n=(p.innerText||'').trim().length; if(n<(p.tagName==='LI'?60:40))return;
        var links=0; p.querySelectorAll('a').forEach(function(a){links+=(a.innerText||'').length;});
        var s=(n-links*1.5)*(p.tagName==='LI'?0.4:1); if(s<=0)return;
        var e=p.parentElement, w=1; for(var i=0;i<3&&e&&e!==document.body;i++){score.set(e,(score.get(e)||0)+s*w);w*=0.6;e=e.parentElement;}
      });
      var best=null,top=0; score.forEach(function(s,e){if(s>top){top=s;best=e;}});
      if(!best||top<350)return 'none';
      var title=(document.querySelector('h1')||{}).innerText||document.title||'', out=[], seen={};
      var walk=document.createTreeWalker(best,NodeFilter.SHOW_ELEMENT,{acceptNode:function(e){
        if(/^(NAV|FOOTER|ASIDE|FORM|SCRIPT|STYLE|NOSCRIPT|BUTTON|IFRAME|SVG)$/i.test(e.tagName)||e.hidden||getComputedStyle(e).display==='none')return NodeFilter.FILTER_REJECT;
        return /^(P|H2|H3|H4|LI|BLOCKQUOTE|PRE|IMG|FIGCAPTION)$/.test(e.tagName)?NodeFilter.FILTER_ACCEPT:NodeFilter.FILTER_SKIP;}});
      var e; while((e=walk.nextNode())&&out.length<900){
        if(e.tagName==='IMG'){var src=e.currentSrc||e.src; if(src&&/^https?:|^data:image/.test(src)&&(e.naturalWidth||e.width)>220&&!seen[src]){seen[src]=1;out.push(['IMG',src,e.alt||'']);}continue;}
        if(e.tagName!=='BLOCKQUOTE'&&e.tagName!=='LI'&&e.parentElement.closest('blockquote,li')&&best.contains(e.parentElement.closest('blockquote,li')))continue;
        var t=(e.innerText||'').trim(); if(!t||t===title||seen[t])continue; seen[t]=1; out.push([e.tagName,t]);
      }
      if(mode==='words')return [title].concat(out.filter(function(x){return x[0]!=='IMG'&&x[0]!=='PRE'&&x[0]!=='FIGCAPTION';}).map(function(x){return /[.!?:]$/.test(x[1])?x[1]:x[1]+'.';})).join(' ').slice(0,20000);
      var dark=matchMedia('(prefers-color-scheme: dark)').matches, box=document.createElement('div'); box.id=ID; box.dataset.was=document.documentElement.style.overflow;
      box.style.cssText='position:fixed;inset:0;z-index:2147483646;'; var root=box.attachShadow({mode:'open'}), st=document.createElement('style');
      st.textContent=':host{all:initial}.s{position:absolute;inset:0;overflow:auto;background:'+(dark?'#1B1E22':'#FBFAF7')+';color:'+(dark?'#E9EBED':'#1D2022')+';font:400 20px/1.62 ui-serif,Georgia,serif;-webkit-font-smoothing:antialiased}'
        +'.i{max-width:680px;margin:0 auto;padding:72px 28px 140px}h1{font:700 42px/1.12 ui-serif,Georgia,serif;letter-spacing:-.02em;margin:0 0 10px;text-wrap:balance}.w{font:500 15px/1.4 -apple-system,sans-serif;color:'+(dark?'#B5BDC3':'#535A60')+';margin:0 0 34px}'
        +'p{margin:0 0 1.1em}h2,h3,h4{font:700 26px/1.25 ui-serif,Georgia,serif;margin:1.7em 0 .5em}h3,h4{font-size:22px}li{margin:0 0 .5em 1.1em}blockquote{margin:1.4em 0;padding:2px 0 2px 22px;border-left:4px solid #FC774D;font-style:italic}pre{font:14px/1.5 ui-monospace,monospace;white-space:pre-wrap;background:'+(dark?'#262A2F':'#EFEDE6')+';padding:16px;border-radius:12px}'
        +'img{display:block;max-width:100%;height:auto;border-radius:14px;margin:1.5em 0}figcaption{font:400 15px/1.45 -apple-system,sans-serif;color:'+(dark?'#B5BDC3':'#535A60')+';margin:-.6em 0 1.6em}'
        +'button{position:fixed;top:16px;right:18px;width:40px;height:40px;border:0;border-radius:12px;background:'+(dark?'#2E3339':'#E9E7E0')+';color:inherit;font:600 17px -apple-system,sans-serif;cursor:pointer}button+button{right:66px}button:focus-visible{outline:3px solid #FC774D}';
      var page=document.createElement('div'); page.className='s'; page.tabIndex=0; var inner=document.createElement('div'); inner.className='i'; page.appendChild(inner);
      function put(tag,text){var n=document.createElement(tag);n.textContent=text;inner.appendChild(n);return n;}
      put('h1',title); var words=out.reduce(function(a,x){return a+(x[0]==='IMG'?0:x[1].split(/\s+/).length);},0); put('div',location.hostname.replace(/^www\./,'')+'  \u00b7  '+Math.max(1,Math.round(words/230))+' min').className='w';
      out.forEach(function(x){ if(x[0]==='IMG'){var m=document.createElement('img');m.src=x[1];m.alt=x[2];inner.appendChild(m);} else put(x[0].toLowerCase(),x[1]); });
      var size=20; function shut(){document.removeEventListener('keydown',key,true);document.documentElement.style.overflow=box.dataset.was||'';box.remove();}
      function key(ev){if(ev.key==='Escape'){ev.stopPropagation();shut();}}
      var x=document.createElement('button');x.textContent='\u2715';x.setAttribute('aria-label','Back to the page');x.onclick=shut; var a=document.createElement('button');a.textContent='Aa';a.setAttribute('aria-label','Larger letters');a.onclick=function(){size=size>=26?18:size+2;page.style.fontSize=size+'px';};
      root.appendChild(st);root.appendChild(page);root.appendChild(x);root.appendChild(a); document.documentElement.appendChild(box); document.documentElement.style.overflow='hidden'; document.addEventListener('keydown',key,true); page.focus(); return 'on';
    }
    """#
}
