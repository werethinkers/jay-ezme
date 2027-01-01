import SwiftUI
import WebKit

// Browser extras: media-only viewing over any page.

// MARK: - Media over the page

/// Runs a small script inside the page. Nothing on the page is deleted: the media view is an overlay,
/// text blur and hide are removed again with "Back to the normal page".
enum PageMedia {
    static func run(_ mode: String, in web: WKWebView) {
        web.evaluateJavaScript("(" + script + ")('" + mode + "')") { _, _ in }
    }

    private static let script = #"""
    function(mode){
      var OV='kd-media-overlay';
      function rm(id){var e=document.getElementById(id);if(e&&e.parentNode)e.parentNode.removeChild(e);}
      function clearText(){var l=document.querySelectorAll('.kd-txt');for(var i=0;i<l.length;i++)l[i].classList.remove('kd-txt');rm('kd-text-style');}
      function restoreVideos(){
        (window.__kdMoved||[]).forEach(function(m){
          try{
            if(m.ph.parentNode){m.ph.parentNode.insertBefore(m.node,m.ph);m.ph.parentNode.removeChild(m.ph);}
            m.node.style.cssText=m.css;
            if(m.controls)m.node.setAttribute('controls','');else m.node.removeAttribute('controls');
            m.node.muted=m.muted;
          }catch(e){}
        });
        window.__kdMoved=[];
      }
      function closeAll(){
        if(window.__kdObs){window.__kdObs.disconnect();window.__kdObs=null;}
        if(window.__kdObs2){window.__kdObs2.disconnect();window.__kdObs2=null;}
        if(window.__kdTimer){clearTimeout(window.__kdTimer);window.__kdTimer=null;}
        restoreVideos();rm(OV);
        if(window.__kdKey){document.removeEventListener('keydown',window.__kdKey,true);window.__kdKey=null;}
      }
      if(mode==='off'){closeAll();clearText();return 'off';}
      if(mode==='pip'){
        var vs=[].slice.call(document.querySelectorAll('video')).filter(function(x){return x.readyState>0;});
        vs.sort(function(a,b){return (b.videoWidth*b.videoHeight)-(a.videoWidth*a.videoHeight);});
        var pv0=vs[0];if(!pv0)return 'none';
        if(pv0.webkitSetPresentationMode){pv0.webkitSetPresentationMode('picture-in-picture');return 'pip';}
        if(pv0.requestPictureInPicture){pv0.requestPictureInPicture();return 'pip';}
        return 'none';
      }
      if(mode==='blur'||mode==='hide'){
        closeAll();clearText();
        var st=document.createElement('style');st.id='kd-text-style';
        st.textContent=mode==='blur'
          ? '.kd-txt{color:transparent!important;text-shadow:0 0 9px rgba(60,60,60,.8)!important}.kd-txt:hover{color:inherit!important;text-shadow:none!important}'
          : '.kd-txt{color:transparent!important;text-shadow:none!important}';
        document.head.appendChild(st);
        var w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT,null);var n;
        while((n=w.nextNode())){
          var p=n.parentElement;
          if(p&&n.nodeValue.trim().length>0&&!/^(SCRIPT|STYLE|NOSCRIPT|TEXTAREA|INPUT)$/.test(p.tagName)){p.classList.add('kd-txt');}
        }
        return mode;
      }
      closeAll();
      window.__kdMoved=[];
      var items=[],known={},vidId=window.__kdVidId||0;
      var m=(mode==='theater'||mode==='strip'||mode==='list')?mode:'wall',idx=0;
      var loading=false,idle=0,done=false,sentinelSeen=false,statusEl=null,countEl=null,body=null,sentinel=null;

      function best(im){
        var a=im.closest&&im.closest('a');
        if(a&&a.href&&/\.(jpe?g|png|gif|webp|avif)([?#]|$)/i.test(a.href))return a.href;
        var ss=im.getAttribute('srcset')||'',bu='',bw=0;
        ss.split(',').forEach(function(p){var q=p.trim().split(/\s+/);if(q[0]){var wd=parseFloat(q[1])||1;if(wd>=bw){bw=wd;bu=q[0];}}});
        if(bu){try{return new URL(bu,document.baseURI).href;}catch(e){}}
        return im.currentSrc||im.src||im.getAttribute('data-src')||'';
      }
      function collect(){
        var added=0;
        function add(o,key){if(!key||known[key])return;known[key]=1;items.push(o);added++;}
        var vids=document.querySelectorAll('video');
        for(var a=0;a<vids.length;a++){
          var vv=vids[a];
          if(!vv.__kdId){vidId++;vv.__kdId=vidId;window.__kdVidId=vidId;}
          if(vv.parentNode)add({t:'video',node:vv,src:'v'+vv.__kdId},'v'+vv.__kdId);
        }
        var frs=document.querySelectorAll('iframe');
        for(var b=0;b<frs.length;b++){var fs=frs[b].src||'';if(/^https?:/i.test(fs)&&/youtube|youtu\.be|vimeo|dailymotion|player|embed|video/i.test(fs))add({t:'frame',src:fs},fs);}
        var ims=document.querySelectorAll('img');
        for(var c=0;c<ims.length;c++){
          var im=ims[c],u=best(im);
          if(!u||u.indexOf('data:image/svg')===0)continue;
          var iw=im.naturalWidth||im.width,ih=im.naturalHeight||im.height;
          if(iw&&ih&&(iw<120||ih<80))continue;
          add({t:'img',src:u,fb:im.currentSrc||im.src||''},u);
        }
        return added;
      }
      function el(tag,css,txt){var e=document.createElement(tag);if(css)e.style.cssText=css;if(txt)e.textContent=txt;return e;}
      function btn(label,fn,bg){var b=el('button','padding:5px 11px;border-radius:8px;border:0;cursor:pointer;color:#fff;background:'+(bg||'#34343a'),label);b.onclick=fn;return b;}
      function play(v,withSound){
        try{
          v.loop=true;v.setAttribute('playsinline','');
          v.muted=!withSound;
          var pr=v.play();
          if(pr&&pr.catch)pr.catch(function(){v.muted=true;try{v.play();}catch(e){}});
        }catch(e){}
      }
      function mediaNode(it,fit,withSound){
        if(it.t==='img'){
          var i=document.createElement('img');i.src=it.src;i.style.cssText=fit;i.decoding='async';
          i.onerror=function(){if(it.fb&&i.src!==it.fb){i.src=it.fb;}};
          return i;
        }
        if(it.t==='video'){
          var v=it.node;
          if(!it.parked&&v.parentNode){
            var ph=document.createComment('kd');v.parentNode.insertBefore(ph,v);
            window.__kdMoved.push({node:v,ph:ph,css:v.style.cssText,controls:v.hasAttribute('controls'),muted:v.muted});
            it.parked=true;
          }
          v.style.cssText=fit+';background:#000';v.setAttribute('controls','');
          if(withSound){setTimeout(function(){play(v,true);},0);}
          else if(window.__kdObs){window.__kdObs.observe(v);}
          return v;
        }
        var f=document.createElement('iframe');f.src=it.src;f.allowFullscreen=true;
        f.setAttribute('allow','autoplay; fullscreen; picture-in-picture');f.style.cssText=fit+';border:0;aspect-ratio:16/9';
        return f;
      }
      function setStatus(t){if(statusEl)statusEl.textContent=t;}
      function updateCount(){if(countEl)countEl.textContent='Media · '+items.length;}

      function addItem(it,n){
        var node;
        if(m==='wall'){
          node=el('div','border-radius:10px;overflow:hidden;background:#1d1d22;cursor:zoom-in');
          node.appendChild(mediaNode(it,'width:100%;height:190px;object-fit:cover;display:block;background:#000',false));
          node.onclick=function(e){var t=e.target.tagName;if(t==='VIDEO'||t==='IFRAME')return;m='theater';idx=n;render();};
        }else if(m==='strip'){
          node=mediaNode(it,'height:76vh;width:auto;max-width:90vw;object-fit:contain;flex:0 0 auto;border-radius:10px',false);
        }else{
          node=el('div','width:min(980px,96%);margin:0 auto 16px');
          node.appendChild(mediaNode(it,'width:100%;height:auto;max-height:88vh;object-fit:contain;display:block;border-radius:10px;background:#000',false));
        }
        if(sentinel&&sentinel.parentNode===body)body.insertBefore(node,sentinel);else body.appendChild(node);
      }

      function loadMore(){
        if(loading||done)return;
        loading=true;setStatus('Loading more…');
        var before=items.length;
        try{
          var bs=document.querySelectorAll('button,a,[role=button]');
          for(var i=0;i<bs.length;i++){var t=(bs[i].textContent||'').trim();if(t.length<30&&/^(load|show|see|view)\s+more|^more$/i.test(t)){bs[i].click();break;}}
        }catch(e){}
        try{window.scrollTo(0,document.documentElement.scrollHeight);}catch(e){}
        window.__kdTimer=setTimeout(function(){
          var added=collect();
          loading=false;
          if(added===0){idle++;if(idle>=2){done=true;}}else{idle=0;}
          if(m==='theater'){updateCount();}
          else if(body){for(var k=before;k<items.length;k++){addItem(items[k],k);}updateCount();}
          setStatus(done?'That is everything found on this page.':'');if(!items.length&&body&&done){body.textContent='No pictures or videos found on this page yet.';}
          if(sentinel){sentinel.textContent='';sentinel.appendChild(done?btn('Look again',function(){done=false;idle=0;loadMore();}):el('span','color:#999','Loading more…'));}
          if(!done&&sentinelSeen&&m!=='theater'){window.__kdTimer=setTimeout(loadMore,250);}
        },1600);
      }

      function render(){
        if(window.__kdObs){window.__kdObs.disconnect();}
        if(window.__kdObs2){window.__kdObs2.disconnect();}
        window.__kdObs=new IntersectionObserver(function(es){es.forEach(function(e){
          var v=e.target;
          if(e.isIntersecting){play(v,false);}else{try{v.pause();}catch(x){}}
        });},{threshold:0.4});
        rm(OV);
        var o=el('div','position:fixed;top:0;left:0;right:0;bottom:0;z-index:2147483647;background:#101012;color:#fff;font:13px -apple-system,Helvetica,sans-serif;display:flex;flex-direction:column');
        o.id=OV;
        var bar=el('div','display:flex;gap:8px;align-items:center;padding:10px 14px;background:#1b1b1f;flex:0 0 auto');
        countEl=el('strong','margin-right:8px','');bar.appendChild(countEl);updateCount();
        [['wall','Wall'],['theater','One by one'],['strip','Filmstrip'],['list','Scroll']].forEach(function(p){
          bar.appendChild(btn(p[1],function(){m=p[0];render();},m===p[0]?'#e8603c':'#34343a'));
        });
        statusEl=el('span','color:#aaa;margin-left:8px','');bar.appendChild(statusEl);
        bar.appendChild(el('span','flex:1'));
        bar.appendChild(btn('Load more',function(){done=false;idle=0;loadMore();}));
        bar.appendChild(btn('Close ✕',closeAll,'#6b2b2b'));
        o.appendChild(bar);
        body=el('div','flex:1;overflow:auto;min-height:0;overscroll-behavior:contain');
        sentinel=null;
        if(!items.length){
          body.appendChild(el('div','padding:40px;text-align:center;color:#aaa','Looking for pictures and videos…'));
          o.appendChild(body);document.documentElement.appendChild(o);
          loadMore();return;
        }
        if(m==='theater'){
          body.style.cssText+=';display:flex;align-items:center;justify-content:center;position:relative;padding:10px';
          var cur=items[idx];
          body.appendChild(mediaNode(cur,'max-width:100%;max-height:100%;object-fit:contain;background:#000',true));
          var go=function(d){
            var next=idx+d;
            if(next>=items.length){if(!done){loadMore();setTimeout(function(){if(idx+1<items.length){idx++;render();}},1900);return;}next=0;}
            if(next<0)next=items.length-1;
            idx=next;render();
          };
          var pv=btn('‹',function(){go(-1);},'rgba(0,0,0,.55)');pv.style.cssText+=';position:absolute;left:14px;top:45%;font-size:26px;width:46px;height:46px;border-radius:23px';
          var nx=btn('›',function(){go(1);},'rgba(0,0,0,.55)');nx.style.cssText+=';position:absolute;right:14px;top:45%;font-size:26px;width:46px;height:46px;border-radius:23px';
          body.appendChild(pv);body.appendChild(nx);
          body.appendChild(el('div','position:absolute;bottom:10px;left:0;right:0;text-align:center;color:#bbb;pointer-events:none',(idx+1)+' of '+items.length));
          window.__kdGo=go;
          if(idx>=items.length-2&&!done)loadMore();
        }else{
          if(m==='wall'){body.style.cssText+=';display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:10px;padding:12px;align-content:start';}
          else if(m==='strip'){body.style.cssText+=';display:flex;gap:14px;align-items:center;overflow-x:auto;overflow-y:hidden;padding:14px';}
          else{body.style.cssText+=';padding:14px';}
          sentinel=el('div',m==='wall'?'grid-column:1/-1;text-align:center;padding:18px':(m==='strip'?'flex:0 0 160px;text-align:center':'text-align:center;padding:18px'));
          body.appendChild(sentinel);
          items.forEach(function(it,n){addItem(it,n);});
          sentinel.appendChild(done?btn('Look again',function(){done=false;idle=0;loadMore();}):el('span','color:#999','Loading more…'));
          window.__kdObs2=new IntersectionObserver(function(es){es.forEach(function(e){sentinelSeen=e.isIntersecting;if(e.isIntersecting&&!done)loadMore();});},{root:body,threshold:0.01});
          window.__kdObs2.observe(sentinel);
        }
        o.appendChild(body);
        document.documentElement.appendChild(o);
      }
      window.__kdKey=function(e){
        if(e.key==='Escape'){closeAll();e.stopPropagation();return;}
        if(m==='theater'&&items.length&&window.__kdGo){
          if(e.key==='ArrowRight'){window.__kdGo(1);e.preventDefault();}
          if(e.key==='ArrowLeft'){window.__kdGo(-1);e.preventDefault();}
        }
      };
      document.addEventListener('keydown',window.__kdKey,true);
      collect();
      render();
      return m+':'+items.length;
    }
    """#
}
