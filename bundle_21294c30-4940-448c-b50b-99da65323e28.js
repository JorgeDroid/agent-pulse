// Canvas orchestrator — composes every frame into one DesignCanvas.
// Each section is one row; each artboard one variation.

function App() {
  return (
    <DesignCanvas title="Agent Pulse" subtitle="Holistic UI/UX refactor · v1 · dark mode">
      {/* 01 — Direction */}
      <DCSection id="mood" title="01 · Visual direction"
                 subtitle="Glassy macOS Tahoe with a breathing pulse. Single accent for state, never decoration.">
        <DCArtboard id="mood" label="Mood board" width={1100} height={620}>
          <MoodBoard />
        </DCArtboard>
      </DCSection>

      {/* 02 — Floating widget (the hero) */}
      <DCSection id="widget" title="02 · Floating widget"
                 subtitle="Adaptive. Hero piece. Three variations × 1 / 3 / 8 agents. Alert states inline.">
        <DCArtboard id="a1" label="A · Pebble  ·  1 agent"  width={300} height={200}><WidgetA1 /></DCArtboard>
        <DCArtboard id="a3" label="A · Pebble  ·  3 agents" width={340} height={260}><WidgetA3 /></DCArtboard>
        <DCArtboard id="a3-alert" label="A · Pebble  ·  alert" width={340} height={260}><WidgetA3 alert /></DCArtboard>
        <DCArtboard id="a8" label="A · Pebble  ·  8+ agents" width={360} height={340}><WidgetA8 /></DCArtboard>

        <DCArtboard id="b1" label="B · Pulse bar  ·  1"  width={340} height={140}><WidgetB1 /></DCArtboard>
        <DCArtboard id="b3" label="B · Pulse bar  ·  3"  width={420} height={140}><WidgetB3 /></DCArtboard>
        <DCArtboard id="b3-alert" label="B · Pulse bar  ·  alert" width={420} height={140}><WidgetB3 alert /></DCArtboard>
        <DCArtboard id="b8" label="B · Pulse bar  ·  8+" width={440} height={200}><WidgetB8 /></DCArtboard>

        <DCArtboard id="c1" label="C · Stack  ·  1 + expanded" width={300} height={220}><WidgetC1 /></DCArtboard>
        <DCArtboard id="c3" label="C · Stack  ·  3" width={320} height={240}><WidgetC3 /></DCArtboard>
        <DCArtboard id="c3-alert" label="C · Stack  ·  alert" width={320} height={240}><WidgetC3 alert /></DCArtboard>
        <DCArtboard id="c8" label="C · Stack  ·  8+ agents" width={340} height={460}><WidgetC8 /></DCArtboard>
      </DCSection>

      {/* 03 — Approval card */}
      <DCSection id="approval" title="03 · Approval card"
                 subtitle="Floating sheet anchored to the originating agent. Keyboard-first. Three flavours.">
        <DCArtboard id="ap-short"     label="Short  ·  2 options"    width={500} height={360}><ApprovalShort /></DCArtboard>
        <DCArtboard id="ap-long"      label="Long  ·  4 numbered"    width={500} height={580}><ApprovalLong /></DCArtboard>
        <DCArtboard id="ap-ambiguous" label="Ambiguous  ·  fallback" width={500} height={500}><ApprovalAmbiguous /></DCArtboard>
      </DCSection>

      {/* 04 — Main window */}
      <DCSection id="main" title="04 · Main window"
                 subtitle="Spacious. Sidebar of sessions, terminal in centre, right activity rail is opt-in.">
        <DCArtboard id="main-default"  label="Default" width={1240} height={780}><MainDefault /></DCArtboard>
        <DCArtboard id="main-empty"    label="Empty  ·  no sessions" width={1240} height={780}><MainEmpty /></DCArtboard>
        <DCArtboard id="main-setup"    label="Setup  ·  permissions" width={1240} height={780}><MainSetup /></DCArtboard>
      </DCSection>

      {/* 05 — Hand-off */}
      <DCSection id="handoff" title="05 · Hand-off"
                 subtitle="Tokens an engineer can lift directly into SwiftUI or CSS.  Motion notes for each signature transition.">
        <DCArtboard id="tokens" label="Tokens · color · type · spacing" width={1100} height={760}><TokenSheet /></DCArtboard>
        <DCArtboard id="motion" label="Motion notes" width={1100} height={760}><MotionNotes /></DCArtboard>
      </DCSection>
    </DesignCanvas>
  );
}

ReactDOM.createRoot(document.getElementById('root')).render(<App />);
