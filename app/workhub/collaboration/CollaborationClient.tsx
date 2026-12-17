"use client";

import { useState } from "react";

type Tab = "chat" | "files" | "meetings" | "whiteboard" | "notes";

export default function CollaborationClient({ displayName }: { displayName: string }) {
  const [tab,setTab]=useState<Tab>("chat");
  const [draft,setDraft]=useState("");
  const [notice,setNotice]=useState("Workspace foundation created. Connect the approved database and AI providers to enable live sync.");
  const tabs: {id:Tab;label:string;icon:string}[]=[
    {id:"chat",label:"Messages",icon:"💬"},{id:"files",label:"Files",icon:"📁"},
    {id:"meetings",label:"Meetings",icon:"🎥"},{id:"whiteboard",label:"Whiteboard",icon:"🧩"},{id:"notes",label:"Notes",icon:"📝"}
  ];
  const submit=(e:React.FormEvent)=>{e.preventDefault();if(!draft.trim())return;setNotice("Message not sent: live message persistence is not enabled yet. Configure the workspace database before using this chat.");};
  return <main style={{minHeight:"calc(100vh - 40px)",background:"#f4f6fa",padding:"24px",color:"#17233b",fontFamily:"var(--font-system, Segoe UI, sans-serif)"}}>
    <div style={{maxWidth:1440,margin:"0 auto"}}>
      <header style={{display:"flex",justifyContent:"space-between",alignItems:"center",gap:16,flexWrap:"wrap",marginBottom:22}}>
        <div><div style={{fontSize:12,fontWeight:700,letterSpacing:1.2,color:"#52627a"}}>WCSA WORKHUB</div><h1 style={{fontSize:28,margin:"5px 0",fontWeight:750}}>AI Collaboration Centre</h1><p style={{margin:0,color:"#65738a",fontSize:14}}>One workspace for WCSA people, ChatGPT and Claude.</p></div>
        <div style={{background:"white",border:"1px solid #dfe5ee",borderRadius:12,padding:"10px 14px",fontSize:13}}>Signed in as <strong>{displayName}</strong></div>
      </header>
      <nav aria-label="Collaboration tools" style={{display:"flex",gap:8,flexWrap:"wrap",borderBottom:"1px solid #dce3ed",paddingBottom:14}}>
        {tabs.map(t=><button key={t.id} onClick={()=>setTab(t.id)} style={{border:tab===t.id?"1px solid #001484":"1px solid #dce3ed",background:tab===t.id?"#001484":"white",color:tab===t.id?"white":"#24334c",borderRadius:9,padding:"10px 14px",fontWeight:650,cursor:"pointer"}}>{t.icon} {t.label}</button>)}
      </nav>
      <div style={{display:"grid",gridTemplateColumns:"minmax(0,1fr) 280px",gap:18,marginTop:18}}>
        <section style={{background:"white",border:"1px solid #dfe5ee",borderRadius:14,minHeight:560,display:"flex",flexDirection:"column",overflow:"hidden"}}>
          <div style={{padding:18,borderBottom:"1px solid #edf0f5",display:"flex",justifyContent:"space-between",alignItems:"center"}}><div><strong>{tabs.find(t=>t.id===tab)?.label} · WCSA General</strong><div style={{fontSize:12,color:"#77849a",marginTop:4}}>Private staff workspace</div></div><span style={{fontSize:12,color:"#a36b17",background:"#fff7e8",padding:"6px 9px",borderRadius:20}}>Setup required</span></div>
          <div style={{padding:24,flex:1,display:"grid",placeItems:"center",textAlign:"center"}}>
            <div style={{maxWidth:480}}><div style={{fontSize:42,marginBottom:12}}>{tab==="chat"?"💬":tab==="files"?"📁":tab==="meetings"?"🎥":tab==="whiteboard"?"🧩":"📝"}</div><h2 style={{fontSize:20,margin:"0 0 8px"}}>{tab==="chat"?"Your shared WCSA conversation starts here":tab==="files"?"Shared documents and generated files":tab==="meetings"?"Meet together with AI assistants":tab==="whiteboard"?"Collaborative brainstorming board":"Shared team notes"}</h2><p style={{color:"#68768c",fontSize:14,lineHeight:1.6,margin:0}}>{tab==="chat"?"Messages, including short greetings, will be stored and synchronised once the live database and realtime channel are configured.":tab==="files"?"Documents created in a conversation will be attached to that conversation and stored in the approved private file store.":tab==="meetings"?"Meeting rooms, voice participation, transcription and AI attendance require a connected meeting provider and explicit participant consent.":tab==="whiteboard"?"A shared canvas with cards, drawing, voting and live cursors will be enabled with realtime collaboration.":"Notes can be created, edited and linked to rooms after workspace storage is configured."}</p></div>
          </div>
          {tab==="chat"&&<form onSubmit={submit} style={{padding:14,borderTop:"1px solid #edf0f5",display:"flex",gap:10}}><input aria-label="Write a message" value={draft} onChange={e=>setDraft(e.target.value)} placeholder="Message the WCSA team…" style={{flex:1,minWidth:0,border:"1px solid #dce3ed",borderRadius:10,padding:"12px 14px",fontSize:14}}/><button type="submit" style={{background:"#001484",color:"white",border:0,borderRadius:10,padding:"0 18px",fontWeight:700}}>Send</button></form>}
        </section>
        <aside style={{display:"flex",flexDirection:"column",gap:14}}>
          <section style={{background:"white",border:"1px solid #dfe5ee",borderRadius:14,padding:16}}><strong>Workspace participants</strong>{[["👤","Christiaan de Villiers","Administrator"],["👥","Communications","Department members"],["✦","ChatGPT","API connection pending"],["✳","Claude","API connection pending"]].map(([i,n,d])=><div key={n} style={{display:"flex",gap:10,alignItems:"center",padding:"12px 0",borderBottom:"1px solid #f0f2f6"}}><span style={{fontSize:20}}>{i}</span><div><div style={{fontSize:13,fontWeight:650}}>{n}</div><div style={{fontSize:11,color:"#78869a"}}>{d}</div></div></div>)}</section>
          <section style={{background:"white",border:"1px solid #dfe5ee",borderRadius:14,padding:16}}><strong>Workspace status</strong><p style={{fontSize:12,color:"#68768c",lineHeight:1.6}}>The interface is in place. Live messages, realtime sync, file uploads, AI replies, voice and meetings remain disabled until their server integrations are configured and tested.</p><div style={{fontSize:12,color:"#9a6518",background:"#fff7e8",borderRadius:8,padding:10}}>🔒 Protected staff route · backend activation pending</div></section>
          <section style={{background:"white",border:"1px solid #dfe5ee",borderRadius:14,padding:16}}><strong>Activity</strong><p style={{fontSize:12,color:"#78869a",marginBottom:0}}>No persisted activity yet.</p></section>
        </aside>
      </div>
      <p role="status" style={{fontSize:12,color:"#68768c",marginTop:14}}>{notice}</p>
    </div>
  </main>;
}
