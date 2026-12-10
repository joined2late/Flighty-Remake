import * as THREE from "three";
const CT={5120:Int8Array,5121:Uint8Array,5122:Int16Array,5123:Uint16Array,5125:Uint32Array,5126:Float32Array}, NC={SCALAR:1,VEC2:2,VEC3:3,VEC4:4,MAT4:16};
export async function load(name){
  const ab=await(await fetch(`/planes/models/${name}.glb`)).arrayBuffer(), dv=new DataView(ab);
  const jl=dv.getUint32(12,true); const j=JSON.parse(new TextDecoder().decode(new Uint8Array(ab,20,jl))); const bin=20+jl;
  const bufs={}; for(const[k,b]of Object.entries(j.buffers)){ bufs[k]= (k==='binary_glTF'||k==='KHR_binary_glTF'||!b.uri)?{ab,off:bin}:{ab:await(await fetch(b.uri)).arrayBuffer(),off:0}; }
  const acc=id=>{const a=j.accessors[id],v=j.bufferViews[a.bufferView],b=bufs[v.buffer],T=CT[a.componentType],n=NC[a.type],sz=T.BYTES_PER_ELEMENT,st=a.byteStride||n*sz,base=b.off+(v.byteOffset||0)+(a.byteOffset||0);const out=new T(a.count*n),d=new DataView(b.ab);
    const g={5120:'getInt8',5121:'getUint8',5122:'getInt16',5123:'getUint16',5125:'getUint32',5126:'getFloat32'}[a.componentType];
    for(let i=0;i<a.count;i++)for(let c=0;c<n;c++)out[i*n+c]=d[g](base+i*st+c*sz,true);return new THREE.BufferAttribute(out,n)};
  const tex={}; for(const[k,t]of Object.entries(j.textures||{})){const im=j.images[t.source],e=im.extensions?.KHR_binary_glTF;let blob;
    if(e){const v=j.bufferViews[e.bufferView],b=bufs[v.buffer];blob=new Blob([new Uint8Array(b.ab,b.off+(v.byteOffset||0),v.byteLength)],{type:e.mimeType})}else blob=await(await fetch(im.uri)).blob();
    const bmp=await createImageBitmap(blob);const x=new THREE.Texture(bmp);x.flipY=false;x.wrapS=x.wrapT=THREE.RepeatWrapping;x.colorSpace=THREE.SRGBColorSpace;x.anisotropy=16;x.needsUpdate=true;x.userData={src:t.source,w:bmp.width,h:bmp.height,bmp};tex[k]=x}
  const mats={}; for(const[k,m]of Object.entries(j.materials||{})){const v={...(m.values||{}),...(m.extensions?.KHR_materials_common?.values||{})},d=v.diffuse;const mm=new THREE.MeshPhysicalMaterial({side:THREE.DoubleSide,roughness:.42,metalness:0,clearcoat:.35,clearcoatRoughness:.3});mm.name=k;
    if(typeof d==='string')mm.map=tex[d];else if(d)mm.color.setRGB(d[0],d[1],d[2],THREE.SRGBColorSpace);const tr=v.transparency??(Array.isArray(d)?d[3]:1);if(tr<1){mm.transparent=true;mm.opacity=tr}mm.userData={v};mats[k]=mm}
  const root=new THREE.Group(); const node=(id,par)=>{const n=j.nodes[id],g=new THREE.Group();g.name=n.name||id;if(n.matrix){g.matrix.fromArray(n.matrix);g.matrix.decompose(g.position,g.quaternion,g.scale)}else{if(n.translation)g.position.fromArray(n.translation);if(n.rotation)g.quaternion.fromArray(n.rotation);if(n.scale)g.scale.fromArray(n.scale)}
    for(const mi of n.meshes||[])for(const p of j.meshes[mi].primitives){if((p.mode??p.primitive??4)!==4)continue;const ge=new THREE.BufferGeometry();ge.setAttribute('position',acc(p.attributes.POSITION));if(p.attributes.NORMAL)ge.setAttribute('normal',acc(p.attributes.NORMAL));const uv=p.attributes.TEXCOORD_0||p.attributes.TEXCOORD;if(uv)ge.setAttribute('uv',acc(uv));if(p.indices)ge.setIndex(acc(p.indices));if(!p.attributes.NORMAL)ge.computeVertexNormals();
      const me=new THREE.Mesh(ge,mats[p.material]);me.name=(n.name||id)+'|'+p.material;me.castShadow=me.receiveShadow=true;g.add(me)}
    par.add(g);for(const c of n.children||[])node(c,g)};
  for(const n of j.scenes[j.scene||Object.keys(j.scenes)[0]].nodes)node(n,root); root.updateMatrixWorld(true);
  return{root,mats,tex,j}}
export {THREE};
window.load=load;window.THREE=THREE;

// ---- studio
let R;export function studio(){if(R)return R;const r=new THREE.WebGLRenderer({alpha:true,antialias:true,preserveDrawingBuffer:true});r.toneMapping=THREE.NoToneMapping;r.shadowMap.enabled=true;r.shadowMap.type=THREE.PCFSoftShadowMap;r.setPixelRatio(1);
  // soft sky dome: bright above, light horizon, darker ground -> cylinder shading like a photo
  const c=document.createElement('canvas');c.width=64;c.height=512;const x=c.getContext('2d');const g=x.createLinearGradient(0,0,0,512);[[0,'#ffffff'],[.32,'#f4f7fb'],[.49,'#dde5ee'],[.52,'#a7adb4'],[.7,'#7d838a'],[1,'#62676e']].forEach(([o,k])=>g.addColorStop(o,k));x.fillStyle=g;x.fillRect(0,0,64,512);const t=new THREE.CanvasTexture(c);t.mapping=THREE.EquirectangularReflectionMapping;t.colorSpace=THREE.SRGBColorSpace;
  const env=new THREE.PMREMGenerator(r).fromEquirectangular(t).texture;return R={r,env}}
// side: +1 looks from +x. Nose must point right.
export function shoot(m,{w=1600,flip=false,tilt=0,sun=1.5,envI=.95,ss=2,pad=.01,near=.1,far=1000}={}){const{r,env}=studio();const s=new THREE.Scene();s.environment=env;s.add(m.root);m.root.updateMatrixWorld(true);
  for(const k of Object.values(m.mats)){k.envMapIntensity=envI}
  const b=new THREE.Box3().setFromObject(m.root,true),z=b.getSize(new THREE.Vector3()),c=b.getCenter(new THREE.Vector3());
  const L=z.z*(1+pad*2),H=z.y*(1+pad*4);const h=Math.round(w*H/L);const cam=new THREE.OrthographicCamera(-L/2,L/2,H/2,-H/2,near,far);const dir=flip?-1:1;
  cam.position.set(c.x+dir*300*Math.cos(tilt),c.y+300*Math.sin(tilt),c.z);cam.lookAt(c);
  const sunL=new THREE.DirectionalLight(0xfffaf0,sun);sunL.position.set(c.x+dir*60,c.y+110,c.z+(flip?1:-1)*25);sunL.target.position.copy(c);sunL.castShadow=true;sunL.shadow.mapSize.set(4096,4096);const sc=sunL.shadow.camera;sc.left=sc.bottom=-45;sc.right=sc.top=45;sc.far=400;sunL.shadow.bias=-.0004;sunL.shadow.normalBias=.04;sunL.shadow.radius=4;s.add(sunL,sunL.target);
  r.setSize(w*ss,h*ss,false);r.setClearColor(0,0);r.render(s,cam);
  const o=document.createElement('canvas');o.width=w;o.height=h;const x=o.getContext('2d');x.imageSmoothingQuality='high';x.drawImage(r.domElement,0,0,w,h);s.remove(m.root);return o}
export const post=async(c,n)=>{const b=await new Promise(r=>c.toBlob(r,'image/png'));await fetch('/'+n,{method:'POST',body:b});return b.size};
export const ALL='a319 a320 a321 a332 a333 a343 a346 a359 a380 b736 b737 b738 b739 b744 b748 b752 b753 b762 b763 b764 b772 b773 b788 b789 bae146 atr42 crj700 crj900 cs100 cs300 e170 e190 q400'.split(' ');
export async function sheet(list,opt={},name='sheet.png',cols=3,tw=640){const cs=[];for(const n of list){try{const m=await load(n);const b=new THREE.Box3().setFromObject(m.root),z=b.getSize(new THREE.Vector3());cs.push([n+' '+z.z.toFixed(1)+'x'+z.y.toFixed(1),opt.shoot?await opt.shoot(m,n,tw):shoot(m,{w:tw,...opt})])}catch(e){cs.push([n+' '+e.message.slice(0,60),null])}}
  const rh=230,rows=Math.ceil(cs.length/cols),o=document.createElement('canvas');o.width=cols*tw;o.height=rows*rh;const x=o.getContext('2d');x.fillStyle=opt.bg||'#9cc0e8';x.fillRect(0,0,o.width,o.height);x.font='16px sans-serif';cs.forEach(([n,c],i)=>{const X=(i%cols)*tw,Y=Math.floor(i/cols)*rh;if(c)x.drawImage(c,X,Y+rh-c.height-4);x.fillStyle='#000';x.fillText(n,X+6,Y+18)});return post(o,name)}
Object.assign(window,{studio,shoot,post,ALL,sheet});

// ---- AC3D (FlightGear) loader: x back, y up
import {toCreasedNormals} from "/render/node_modules/three/examples/jsm/utils/BufferGeometryUtils.js";
const img=async u=>{const t=await new THREE.TextureLoader().loadAsync(u);t.colorSpace=THREE.SRGBColorSpace;t.wrapS=t.wrapT=THREE.RepeatWrapping;t.anisotropy=16;return t};
async function ac(url,texs,skip){const L=(await(await fetch(url)).text()).split(/\r?\n/);let i=0;const M=[];const g0=new THREE.Group();const cache={};
  const mat=async(m,t)=>{const k=m+'|'+t;if(cache[k])return cache[k];const c=M[m]||[.8,.8,.8,0];const x=new THREE.MeshPhysicalMaterial({side:THREE.DoubleSide,roughness:.42,clearcoat:.35,clearcoatRoughness:.3});x.name='m'+m+(t||'');if(t&&texs[t])x.map=texs[t];else x.color.setRGB(c[0],c[1],c[2],THREE.SRGBColorSpace);if(c[3]>0){x.transparent=true;x.opacity=1-c[3]}return cache[k]=x};
  const obj=async par=>{const g=new THREE.Group();par.add(g);let V=[],tex=null,name='',rep=[1,1],off=[0,0],cr=40;const by={};
    while(i<L.length){const l=L[i++].trim(),a=l.split(/\s+/);
      if(a[0]==='name')name=l.slice(5).replace(/"/g,'');else if(a[0]==='data'){const n=+a[1];let r=0;while(r<n+1&&i<L.length)r+=L[i++].length+1}
      else if(a[0]==='texture')tex=l.match(/"(.*)"/)[1];else if(a[0]==='texrep')rep=[+a[1],+a[2]];else if(a[0]==='texoff')off=[+a[1],+a[2]];else if(a[0]==='crease')cr=+a[1];
      else if(a[0]==='loc')g.position.set(+a[1],+a[2],+a[3]);else if(a[0]==='rot'){const r=a.slice(1).map(Number);g.quaternion.setFromRotationMatrix(new THREE.Matrix4().set(r[0],r[3],r[6],0,r[1],r[4],r[7],0,r[2],r[5],r[8],0,0,0,0,1))}
      else if(a[0]==='numvert'){const n=+a[1];for(let k=0;k<n;k++)V.push(L[i++].trim().split(/\s+/).map(Number))}
      else if(a[0]==='SURF'){const f=parseInt(a[1]);let m=0;let R=[];while(1){const b=L[i++].trim().split(/\s+/);if(b[0]==='mat')m=+b[1];else if(b[0]==='refs'){const n=+b[1];for(let k=0;k<n;k++)R.push(L[i++].trim().split(/\s+/).map(Number));break}}
        if((f&15)===0&&R.length>2){const o=by[m]??={p:[],u:[]};for(let k=1;k<R.length-1;k++)for(const q of[R[0],R[k],R[k+1]]){o.p.push(...V[q[0]].slice(0,3));o.u.push(q[1]*rep[0]+off[0],q[2]*rep[1]+off[1])}}}
      else if(a[0]==='kids'){for(const[m,o]of Object.entries(by)){if(skip&&skip.test(name))continue;let ge=new THREE.BufferGeometry();ge.setAttribute('position',new THREE.Float32BufferAttribute(o.p,3));ge.setAttribute('uv',new THREE.Float32BufferAttribute(o.u,2));ge=toCreasedNormals(ge,Math.max(cr,35)*Math.PI/180);const me=new THREE.Mesh(ge,await mat(+m,tex));me.name=name;me.castShadow=me.receiveShadow=true;g.add(me)}
        const n=+a[1];for(let k=0;k<n;k++){while(!L[i].startsWith('OBJECT'))i++;i++;await obj(g)}return}}};
  while(i<L.length){const l=L[i++];if(l.startsWith('MATERIAL')){const r=l.match(/rgb\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)/),t=l.match(/trans\s+([\d.]+)/);M.push([+r[1],+r[2],+r[3],t?+t[1]:0])}else if(l.startsWith('OBJECT')){await obj(g0)}}
  return g0}
const at=(g,x=0,z=0,y=0,p=0)=>{const h=new THREE.Group();h.add(g);h.position.set(x,z,-y);h.rotation.z=p*Math.PI/180;return h};
const fin=(g)=>{const r=new THREE.Group();g.rotation.y=-Math.PI/2;r.add(g);const mats={};r.traverse(m=>{if(m.isMesh)mats[m.material.uuid]=m.material});return{root:r,mats,tex:{}}};
// a dark cabin behind cut-out windows
const slab=(g,x,y)=>{const m=new THREE.Mesh(new THREE.BoxGeometry(x[1]-x[0],y[1]-y[0],.05),new THREE.MeshBasicMaterial({color:0x1d232b}));m.position.set((x[0]+x[1])/2,(y[0]+y[1])/2,0);m.name='cabin';g.add(m)};
const NEO={a319neo:['A319neo-blank.png',32.0212,30.1236],a320neo:['A320neo-Blank.png',34.1512,32.2536],a321neo:['../paint/w_a321.png',36.8212,34.9236]};
async function neo(k){const B='/planes/neo/',[paint,h,v]=NEO[k];const P=await img(B+paint),W=await img(B+'wings_texture.png'),N=await img(B+'neo.png'),C=await img(B+'chrome.png');const T={'A320neo.png':P,'A319neo.png':P,'A321neo.png':P,'wings_texture.png':W,'neo.png':N,'NWA.png':await img(B+'A320neo_flat.png')};
  const sk=window.__doors?/NGAct|slat2|Seat|cockpit|Strut|Tire/i:/NGAct|^doorl|slat2|Seat|cockpit|Strut|Tire/i,g=new THREE.Group();g.add(await ac(B+k+'.fuselage.ac',T,sk));g.add(at(await ac(B+'a320.wings.ac',T),15.28,-1.06019));g.add(at(await ac(B+'a320neo.winglets.ac',T),15.28,-1.06019));g.add(at(await ac(B+'a320.hstab.ac',T),h));g.add(at(await ac(B+'a320.vstab.ac',T),v));
  for(const s of[-1,1]){const e=new THREE.Group();e.add(await ac(B+'a320.nacelle.cfmleapx.ac',T));e.add(await ac(B+'cfmleapx.ac',T));e.add(await ac(B+'a320.pylon.cfmleapx.left.ac',T));g.add(at(e,15.28-1.38,-1.06019-1.017,s*5.755,-2.2))}slab(g,k==='a320neo'?[6.5,32]:k==='a319neo'?[8.3,29]:[6,37],[-.6,1.5]);return fin(g)}
async function atr(){const B='/planes/atr/',P=await img(B+'blank.png'),T={'EXK.png':P,'wheel.png':P,'propblur4.png':null};const g=new THREE.Group();g.add(at(await ac(B+'ATR-72-500.ac',T,/Gear|Int$|Stair|NoWindows|Well/),-10.45,-2.566));for(const s of[-1,1])g.add(at(await ac(B+'ATR-72-500-engine.ac',T,/Blur|Blades4/),-4.827-10.45,-.61-2.566,s*3.86));slab(g,[-10.45-9.5,-10.45+7],[-2.566-1.9,-2.566-.7]);slab(g,[-10.45-12.1,-10.45-10.8],[-2.566-1.75,-2.566-1.15]);{const b=new THREE.Mesh(new THREE.BoxGeometry(1.02,.55,.5),new THREE.MeshBasicMaterial({color:0xe6e8eb}));b.name='bay';g.add(b);window.__bay=b;b.position.set(-10.45+window.__bx,-2.566+window.__by,0)}return fin(g)}

// ---- blank paint for the models that come in a manufacturer's demo colours
const PAINT={a321:{'A321-House':'w_a321'},a343:{'House':'w_a343'},a346:{'Default':'w_a346'},a359:{'a350xwb':'w_a350','wings':'w_a350w'},a380:{'F-WWDD':'w_a380'},b744:{'BOE':'w_b744'},b752:{'FIN':'w_b757'},b772:{'paint1':'w_b777'},b788:{'BOE':'w_b788'},b789:{'BOE':'w_b789'},q400:{'Q400_House':'w_q400'}};
export async function plane(n){if(NEO[n])return neo(n);if(n==='atr72')return atr();const m=await load(n);if(window.__max===n){window.__max=null;await toMax(m)}for(const[k,f]of Object.entries(PAINT[n]||{})){const t=await img('/planes/paint/'+f+'.png');t.flipY=false;t.needsUpdate=true;for(const x of Object.values(m.mats))if(x.map&&x.map.userData.src?.startsWith(k)){x.map=t;x.needsUpdate=true}}return m}
Object.assign(window,{plane,ac});

// ---- final pass
const LEN={a319:33.84,a319neo:33.84,a320:37.57,a320neo:37.57,a321:44.51,a321neo:44.51,a332:58.82,a333:63.66,a343:63.69,a346:75.36,a359:66.8,a380:72.72,b737:33.63,b738:39.47,b739:42.11,b744:70.66,b748:76.25,b752:47.32,b753:54.43,b762:48.51,b763:54.94,b764:61.37,b772:63.73,b773:73.86,b788:56.72,b789:62.81,bae146:28.6,atr42:22.67,atr72:27.17,crj700:32.3,crj900:36.2,cs100:35,cs300:38.7,e170:29.9,e190:36.24,q400:32.8};
const GAIN={a319:1.16,a320:1.16,cs100:1.75,cs300:1.75,bae146:1.12,b737:1.08,b738:1.08,b739:1.08,b762:1.06,b763:1.06,b764:1.08};
NEO.a320neo[0]='w_a320neo.png';NEO.a319neo[0]='w_a319neo.png';
function clean(m,n,painted){for(const x of Object.values(m.mats))if(x.name==='Material_002-effect'&&n==='a359'||x.map&&x.opacity<.8&&/neo/.test(n)){x.map=null;x.transparent=true;x.opacity=.9}for(const x of Object.values(m.mats))if(x.transparent&&!x.map&&x.opacity>.05&&x.opacity<.99&&!/fr24|bypass/.test(x.name)){x.color.set(0x1b222b);x.opacity=.94;x.roughness=.12;x.userData.glass=true}m.root.traverse(q=>{if(q.isMesh&&q.name==='cabin'){q.castShadow=false}if(q.isMesh&&q.material.map?.userData?.src?.startsWith('cargo-door'))q.visible=false});const prop=/atr72|q400/.test(n),lift={b762:.5,b763:.5,b764:.35,cs100:.6,cs300:.6}[n],GN=GAIN[n]||1,seen=new Map();
  for(const x of Object.values(m.mats)){if(x.isMeshBasicMaterial||x.userData.glass)continue;
    if(x.userData.livery){x.color.setScalar(1);x.needsUpdate=true;continue}if(x.map&&x.map.image){let t=seen.get(x.map);if(!t){const im=x.map.image,c=document.createElement('canvas');c.width=im.width;c.height=im.height;const g=c.getContext('2d',{willReadFrequently:true});g.drawImage(im,0,0);const d=g.getImageData(0,0,c.width,c.height),p=d.data;
      for(let i=0;i<p.length;i+=4){if(lift)for(let q=0;q<3;q++){const v=Math.min(255,p[i+q]*GN);if(v>120)p[i+q]=250-(250-v)*(v>170?lift:lift+(1-lift)*(170-v)/50);else p[i+q]=v}const r=p[i],G=p[i+1],b=p[i+2],mx=Math.max(r,G,b),mn=Math.min(r,G,b),s=mx?(mx-mn)/mx:0;if(prop)continue;
        if(n!=='b764'&&s>.18&&r>=G&&G>b&&G>r*.72&&mx>90){const k=Math.min(1,(s-.18)/.15);p[i]=r+(38-r)*k;p[i+1]=G+(43-G)*k;p[i+2]=b+(50-b)*k}      // lit cabin windows -> dark
        else if(s>.3&&mx>60){const l=Math.min(235,mx*.85);p[i]=p[i+1]=p[i+2]=l}}
      g.putImageData(d,0,0);t=new THREE.CanvasTexture(c);for(const k of['flipY','wrapS','wrapT','anisotropy','colorSpace'])t[k]=x.map[k];t.userData=x.map.userData;seen.set(x.map,t)}x.map=t}
    else{const c=x.color,s=Math.max(c.r,c.g,c.b)-Math.min(c.r,c.g,c.b);if(s>.3)c.setScalar(.5)}
    const k=lift?1:GN;const l=(x.color.r+x.color.g+x.color.b)/3;if(x.map)x.color.multiplyScalar(k);else if(l>.55&&!x.transparent)x.color.setScalar(.92);
    x.needsUpdate=true;
    x.onBeforeCompile=s=>{s.fragmentShader=s.fragmentShader.replace('#include <opaque_fragment>','#include <opaque_fragment>\n if(!gl_FrontFacing&&uDark>.5)gl_FragColor.rgb*=.08;').replace('void main() {','uniform float uDark;\nvoid main() {');s.uniforms.uDark={value:m.flipSafe===false?0:1}}}
  m.root.traverse(q=>{if(q.isMesh&&(q.material.map?.userData?.src?.startsWith('lights_png')||q.name.startsWith('eng_')&&false))q.visible=false})}
function silhouette(px,W,H){ // top of the body between the fin and the nose -> crown row
  const top=[];for(let x=Math.round(W*.34);x<W*.72;x+=3){for(let y=0;y<H;y++)if(px[(y*W+x)*4+3]>200){top.push(y);break}}top.sort((a,b)=>a-b);return top[Math.floor(top.length*.6)]}
const cv=(w,h)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c};
const MW=4200;
const mirror=c=>{const o=cv(c.width,c.height),x=o.getContext('2d');x.translate(c.width,0);x.scale(-1,1);x.drawImage(c,0,0);return o};
// The aircraft's left side, worked on mirrored (nose right) and turned back at the end.
const port=(m,o)=>mirror(shoot(m,{...o,flip:true}));
function raw(m,mat){const{r}=studio();const b=new THREE.Box3().setFromObject(m.root,true);return b}
export async function final(n,{w=1200}={}){return renderModel(await plane(n),n,w,false)}
async function renderModel(m,n,w,painted){m.flipSafe=false;clean(m,n,painted);const base=port(m,{w:MW,ss:1,pad:.01});
  const W=base.width,H=base.height,g=base.getContext('2d',{willReadFrequently:true}),d=g.getImageData(0,0,W,H),p=d.data;
  // holes (windows you can see straight through) are dark cabin, not sky: everything not connected to the outside
  const out=new Uint8Array(W*H),st=[];for(let x=0;x<W;x++)st.push(x,(H-1)*W+x);for(let y=0;y<H;y++)st.push(y*W,y*W+W-1);
  while(st.length){const q=st.pop();if(out[q]||p[q*4+3]>250)continue;out[q]=1;const x=q%W;if(x>0)st.push(q-1);if(x<W-1)st.push(q+1);if(q>=W)st.push(q-W);if(q<W*(H-1))st.push(q+W)}
  for(let q=0;q<W*H;q++)if(!out[q]){const a=p[q*4+3]/255;if(a<1){const k=q*4;p[k]=p[k]*a+30*(1-a);p[k+1]=p[k+1]*a+35*(1-a);p[k+2]=p[k+2]*a+42*(1-a);p[k+3]=255}}
  g.putImageData(d,0,0);
  // true extent from pixels (some models carry stray geometry)
  let x0=W,x1=0,y0=H,y1=0;const col=new Uint32Array(W),row=new Uint32Array(H);for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(p[(y*W+x)*4+3]>60){col[x]++;row[y]++}
  for(let x=0;x<W;x++)if(col[x]>1){x0=Math.min(x0,x);x1=Math.max(x1,x)}for(let y=0;y<H;y++)if(row[y]>1){y0=Math.min(y0,y);y1=Math.max(y1,y)}
  const B=new THREE.Box3().setFromObject(m.root,true),Z=B.getSize(new THREE.Vector3()),C=B.getCenter(new THREE.Vector3()),mpp=Z.z*1.02/W,bodyL=(x1-x0+1)*mpp,bodyH=(y1-y0+1)*mpp;
  const crown=silhouette(p,W,H),yOf=r=>C.y+(H/2-r)*mpp;
  // fin mask: above the crown line, in the tail, near the centreline (leaves out a T-tail's stabiliser)
  const crownY=yOf(crown)+bodyH*.004,tailZ=C.z-( (x0+(x1-x0)*.36) -W/2)*mpp;
  const mk=new THREE.ShaderMaterial({side:THREE.DoubleSide,uniforms:{c:{value:crownY},z:{value:tailZ},x:{value:C.x}},vertexShader:'varying vec3 w;void main(){w=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(w,1.);}',fragmentShader:'varying vec3 w;uniform float c,z,x;void main(){float f=(w.y>c&&w.z>z&&abs(w.x-x)<.75)?1.:0.;gl_FragColor=vec4(f,f,f,1.);}'});
  const keep=[];m.root.traverse(q=>{if(q.isMesh){keep.push([q,q.material]);q.material=mk}});const mask=port({root:m.root,mats:{}},{w:MW,ss:1,pad:.01});
  const md=mask.getContext('2d').getImageData(0,0,W,H);for(let q=0;q<W*H;q++){const v=md.data[q*4];md.data[q*4]=md.data[q*4+1]=md.data[q*4+2]=0;md.data[q*4+3]=v}mask.getContext('2d').putImageData(md,0,0);
  // keep only the fin itself, not antennas on the roof
  {const M=mask.getContext('2d').getImageData(0,0,W,H),q4=M.data,lab=new Int32Array(W*H);let best=0,bl=0,L=0;for(let s0=0;s0<W*H;s0++){if(lab[s0]||q4[s0*4+3]<40)continue;L++;let n=0;const st=[s0];lab[s0]=L;while(st.length){const q=st.pop();n++;for(const t of[q-1,q+1,q-W,q+W])if(t>=0&&t<W*H&&!lab[t]&&q4[t*4+3]>=40){lab[t]=L;st.push(t)}}if(n>best){best=n;bl=L}}for(let q=0;q<W*H;q++)if(lab[q]!==bl&&!(lab[q]&&false))q4[q*4+3]=lab[q]?0:(q4[q*4+3]);mask.getContext('2d').putImageData(M,0,0)}
  const h=Math.round(w*bodyH/LEN[n]);const fit=c=>{let s=cv(w*2,h*2),x=s.getContext('2d');x.imageSmoothingQuality='high';x.drawImage(c,x0,y0,x1-x0+1,y1-y0+1,0,0,w*2,h*2);const o=cv(w,h);x=o.getContext('2d');x.imageSmoothingQuality='high';x.drawImage(s,0,0,w,h);return o};
  if(window.__extra)return await window.__extra({m,n,fit,port,W,H,B,C,keep});
  const B2=fit(base),M2=fit(mask),c2=B2.getContext('2d');c2.imageSmoothingQuality='high';
  // row-by-row patch: continue the skin shading from just left of the box
  const patch=(x,y,bw,bh)=>{const d=c2.getImageData(x-3,y,1,bh);for(let i=0;i<bh;i++){if(d.data[i*4+3]<250){c2.clearRect(x,y+i,bw,1)}c2.fillStyle=`rgba(${d.data[i*4]},${d.data[i*4+1]},${d.data[i*4+2]},${d.data[i*4+3]/255})`;c2.fillRect(x,y+i,bw,1)}};
  if(w===1200&&n==='atr72')patch(627,291,47,27);
  if(w===1200&&n==='b789'){patch(415,221,54,35);c2.fillStyle='#1a1f27';c2.beginPath();[[1127.6,196.6],[1132.5,189],[1146.5,187],[1156,195.6],[1168,198.6],[1140,199.7]].forEach(([x,y],i)=>i?c2.lineTo(x,y):c2.moveTo(x,y));c2.closePath();c2.fill();c2.strokeStyle='#c9ced4';c2.lineWidth=1.1;c2.beginPath();c2.moveTo(1146.5,187);c2.lineTo(1153,199);c2.stroke()}
  return{base:mirror(B2),mask:mirror(M2),info:{n,model:+bodyL.toFixed(2),real:LEN[n],h}}}
export async function exportAll(list){const r=[];for(const n of list){const f=await final(n);for(const[c,k]of[[f.base,''],[f.mask,'-fin']]){const b=await new Promise(q=>c.toBlob(q,'image/webp',k?.8:.9));await fetch('/x-'+n+k+'.webp',{method:'POST',body:b})}r.push([n,f.info.h])}return r}
export const tint=(f,color)=>{const{base:b,mask:k}=f,t=cv(b.width,b.height),x=t.getContext('2d');x.drawImage(k,0,0);x.globalCompositeOperation='source-in';x.fillStyle=color;x.fillRect(0,0,t.width,t.height);const o=cv(b.width,b.height),y=o.getContext('2d');y.drawImage(b,0,0);y.globalCompositeOperation='multiply';y.drawImage(t,0,0);y.globalCompositeOperation='destination-in';y.drawImage(b,0,0);return o};
export async function proof(list,name,cols=3,opt={}){const tw=640,rh=225,o=cv(cols*tw,Math.ceil(list.length/cols)*rh),x=o.getContext('2d');x.fillStyle='#9cc0e8';x.fillRect(0,0,o.width,o.height);x.font='15px sans-serif';const C=['#e0001b','#5b1f69','#003366','#006564','#ff5a00','#111111','#0078d2'],e=[];
  for(let i=0;i<list.length;i++){const X=i%cols*tw,Y=Math.floor(i/cols)*rh;x.fillStyle='#000';try{const f=await final(list[i],opt),c=tint(f,C[i%7]);const h=Math.round((tw-16)*c.height/c.width);x.imageSmoothingQuality='high';x.drawImage(c,X+8,Y+rh-h-3,tw-16,h);x.fillText(`${list[i]}  ${f.info.model} / ${f.info.real} m`,X+190,Y+15)}catch(r){e.push(list[i]+' '+r.stack.slice(0,300))}}await post(o,name);return e}
window.__bx=-1.13;window.__by=-3.09;Object.assign(window,{exportAll,clean,final,tint,proof,LEN});

// ---- airline liveries: swap the body paint for the airline's, keep cabin glass dark
export async function livery(n,al,w=1200){const m=await plane(n);let main=null,best=0;
  if(NEO[n]){main='NEO'}else{m.root.updateMatrixWorld(true);m.root.traverse(q=>{if(q.isMesh&&q.material.map){const b=new THREE.Box3().setFromObject(q),s=b.getSize(new THREE.Vector3());const L=s.z*(s.x<9?1:.3);if(L>best){best=L;main=q.material.map}}})}
  const t=await img(`/planes/liv/${n}_${al}.png`);const isNeo=!!NEO[n];t.flipY=isNeo;t.needsUpdate=true;
  const same=(x)=>isNeo?/A3\d\dneo\.png$/.test(x.name):(x.map===main||(main.userData?.src&&x.map.userData?.src===main.userData.src));
  for(const x of Object.values(m.mats))if(x.map&&(same(x)||(/b73[79]/.test(n)&&x.map.image.width>=1024))){x.map=t;x.userData.livery=true;x.needsUpdate=true}
  return renderModel(m,n,w,true)}
window.livery=livery;

export async function exportLiveries(list,w=900){const bad=[];for(const[k,a]of list){try{const f=await livery(k,a,w);const b=await new Promise(q=>f.base.toBlob(q,'image/webp',.86));await fetch('/v-'+k+'-'+a+'.webp',{method:'POST',body:b})}catch(e){bad.push(k+a+String(e&&e.message))}}return bad}
window.exportLiveries=exportLiveries;

// ---- 737 MAX: the 737-800/900 with the neo's LEAP engine (scaled to the LEAP-1B fan), moved forward and up, and split winglets
async function toMax(m){const eng=/^(engnose|ductinner|engcore|fan|tailpipe|No2|lreverserib|fwdpylon|fairing3$)/;m.root.updateMatrixWorld(true);m.root.traverse(q=>{if(q.isMesh&&eng.test(q.name.split('|')[0]))q.visible=false});
  for(const q of[...m.root.children])(function w(q){for(const c of[...q.children])w(c);if(q.isMesh&&!q.visible)q.removeFromParent()})(q);
  const s=await plane('a320neo');s.root.updateMatrixWorld(true);const g=new THREE.Group(),K=.885;s.root.traverse(q=>{if(q.isMesh&&/^(Nacelle|Reverser|cone|fan|Pylon)$/.test(q.name)){const c=new THREE.Mesh(q.geometry.clone().applyMatrix4(q.matrixWorld),q.material.clone());c.name='max'+q.name;c.castShadow=c.receiveShadow=true;if(c.material.map&&c.material.opacity<.8){c.material.map=null;c.material.opacity=.9}g.add(c);m.mats['max'+c.uuid]=c.material}});
  g.scale.setScalar(K);const b=new THREE.Box3().setFromObject(g),z=b.min.z;for(const c of[...g.children]){const side=new THREE.Box3().setFromObject(c).getCenter(new THREE.Vector3()).x>0?1:-1;c.position.x+=side*(5.15/K-5.75)}
  g.position.set(0,window.__my??.78,(window.__mz??-7.05)-z);m.root.add(g);
  const add=[];m.root.traverse(q=>{if(q.isMesh&&q.name.startsWith('WingletL'))add.push(q)});for(const q of add){const geo=q.geometry.clone().applyMatrix4(q.matrixWorld),B=new THREE.Box3().setFromBufferAttribute(geo.getAttribute('position'));geo.applyMatrix4(new THREE.Matrix4().makeTranslation(0,B.min.y+.05,0).multiply(new THREE.Matrix4().makeScale(1,-.42,1)).multiply(new THREE.Matrix4().makeTranslation(0,-B.min.y,0)));const c=new THREE.Mesh(geo,q.material);c.name='maxwinglet';m.root.add(c)}
  return m}
window.maxOf=async(n,al,w=1200)=>{window.__max=n;try{return al?await livery(n,al,w):await final(n,{w})}finally{window.__max=null}};
window.save=async(c,name,q=.9)=>{const b=await new Promise(r=>c.toBlob(r,'image/webp',q));await fetch('/'+name,{method:'POST',body:b})};
window.toMax=toMax;

// ---- paint transfer: flat paint maps (no light, wings and engines cut away) and masks of the skin that can be painted
const RAD={a319:1.98,a320:1.98,a321:1.98,a319neo:1.98,a320neo:1.98,a321neo:1.98,a332:2.82,a333:2.82,a343:2.82,a346:2.82,a359:2.98,a380:3.57,b737:1.88,b738:1.88,b739:1.88,b38m:1.88,b744:3.25,b748:3.25,b752:1.88,b753:1.88,b762:2.52,b763:2.52,b764:2.52,b772:3.1,b773:3.1,b788:2.89,b789:2.89,bae146:1.78,atr42:1.44,atr72:1.44,crj700:1.35,crj900:1.35,cs100:1.85,cs300:1.85,e170:1.51,e190:1.51,q400:1.35};
const put=async(c,name)=>{const b=await new Promise(r=>c.toBlob(r,'image/png'));await fetch('/'+name,{method:'POST',body:b})};
async function withExtra(fn,run){window.__extra=fn;try{return await run()}finally{window.__extra=null}}
window.flat=(n,al)=>withExtra(async({m,fit,port,keep})=>{for(const[q,mt]of keep){q.material=new THREE.MeshBasicMaterial({map:mt.map||null,color:mt.userData.glass?0x1b222b:mt.map?0xffffff:mt.color,side:THREE.DoubleSide,transparent:!!mt.userData.glass})}
  const c=port({root:m.root,mats:{}},{w:4200,ss:1,pad:.01,near:300-(RAD[n]+.22),far:300.02});await put(mirror(fit(c)),`flat-${n}-${al||'blank'}.png`);return 1},()=>al?livery(n,al,2400):final(n,{w:2400}));
window.skin=(n)=>withExtra(async({m,fit,port,keep,C})=>{const mk=new THREE.ShaderMaterial({side:THREE.DoubleSide,uniforms:{r:{value:RAD[n]+.22},x:{value:C.x}},vertexShader:'varying vec3 w;void main(){w=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(w,1.);}',fragmentShader:'varying vec3 w;uniform float r,x;void main(){float f=abs(w.x-x)<r?1.:0.;gl_FragColor=vec4(f,f,f,1.);}'});
  for(const[q]of keep)q.material=mk;await put(mirror(fit(port({root:m.root,mats:{}},{w:4200,ss:1,pad:.01}))),`skin-${n}.png`);return 1},()=>n==='b38m'?maxOf('b738',null,1200):final(n,{w:1200}));
window.RAD=RAD;
