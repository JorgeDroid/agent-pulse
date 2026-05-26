// Mood board — establishes the visual language.  One direction (the user
// picked Glassy Tahoe + Breathing pulse), so this is a single rich
// statement piece rather than competing options.

function MoodBoard() {
  return (
    <Desktop hint="Mood board · v1">
      <div style={{
        position: 'absolute', inset: 24,
        display: 'grid',
        gridTemplateColumns: '1.3fr 1fr',
        gridTemplateRows: 'auto 1fr',
        gap: 16,
      }}>
        {/* Hero — the breathing pulse, full size */}
        <Glass style={{ gridColumn: '1', gridRow: '1 / 3', padding: 36, display: 'flex',
                        flexDirection: 'column', justifyContent: 'space-between', position: 'relative', overflow: 'hidden' }}>
          <div>
            <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', letterSpacing: '0.12em', textTransform: 'uppercase' }}>
              Visual direction
            </div>
            <h1 style={{ font: 'var(--ap-text-display)', margin: '12px 0 8px', letterSpacing: '-0.02em' }}>
              Calm instrument.<br/>Urgent only when asked.
            </h1>
            <p style={{ font: 'var(--ap-text-body)', color: 'var(--ap-text-2)', maxWidth: 460, marginTop: 4 }}>
              Translucent Tahoe-era materials over a deep ink desktop.  A single
              breathing motif — soft opacity and scale — connects every dot,
              ring and loading state.  Color is reserved for status, never
              decoration.
            </p>
          </div>

          {/* The hero pulse */}
          <div style={{ position: 'relative', alignSelf: 'center', width: 240, height: 240,
                        display: 'flex', alignItems: 'center', justifyContent: 'center', marginBlock: 24 }}>
            {[1, 2, 3, 4].map((i) => (
              <div key={i} style={{
                position: 'absolute', width: 60 + i * 36, height: 60 + i * 36, borderRadius: '50%',
                border: `1px solid oklch(0.80 0.16 165 / ${0.6 - i * 0.12})`,
                animation: `ap-breathe ${2400 + i * 300}ms var(--ap-ease) ${i * 200}ms infinite`,
              }} />
            ))}
            <div style={{ width: 38, height: 38, borderRadius: '50%', background: 'var(--ap-streaming)',
                          boxShadow: '0 0 60px var(--ap-streaming), 0 0 0 0.5px oklch(0 0 0 / 0.25)',
                          animation: 'ap-breathe 2400ms var(--ap-ease) infinite' }} />
          </div>

          <div style={{ display: 'flex', gap: 24, font: 'var(--ap-text-small)', color: 'var(--ap-text-3)' }}>
            <Pillar n="01" label="Breathing pulse" sub="2.6s cycle, decelerated" />
            <Pillar n="02" label="Glass over ink" sub="36px blur · 0.55α" />
            <Pillar n="03" label="One accent at a time" sub="state, not chrome" />
          </div>
        </Glass>

        {/* State / color */}
        <Glass style={{ padding: 20, display: 'flex', flexDirection: 'column', gap: 14 }}>
          <SectionLabel>State accents</SectionLabel>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
            <StateSwatch state="idle"      name="Idle"      hex="oklch 0.62 / slate" />
            <StateSwatch state="quiet"     name="Quiet"     hex="oklch 0.74 / blue" />
            <StateSwatch state="streaming" name="Streaming" hex="oklch 0.80 / mint" />
            <StateSwatch state="approval"  name="Approval"  hex="oklch 0.82 / amber" />
          </div>
          <div style={{ marginTop: 4, font: 'var(--ap-text-meta)', color: 'var(--ap-text-4)' }}>
            All accents share L≈0.78  ·  C≈0.16  ·  Hue rotates
          </div>
        </Glass>

        {/* Type + materials */}
        <Glass style={{ padding: 20, display: 'flex', flexDirection: 'column', gap: 14 }}>
          <SectionLabel>Type & material</SectionLabel>
          <div>
            <div style={{ font: '600 22px/1.1 var(--ap-font-display)', letterSpacing: '-0.015em' }}>Inter Display</div>
            <div style={{ font: '450 13px/1.3 var(--ap-font-ui)', color: 'var(--ap-text-2)', marginTop: 2 }}>
              Inter Text · 13/19 · default UI
            </div>
            <div style={{ font: 'var(--ap-text-code)', color: 'var(--ap-text-3)', marginTop: 4 }}>
              JetBrains Mono · terminal & paths
            </div>
          </div>
          <div style={{ display: 'flex', gap: 8, marginTop: 'auto' }}>
            <MatSample tint="oklch(0.22 0.008 260 / 0.55)" label="G1" />
            <MatSample tint="oklch(0.26 0.008 260 / 0.42)" label="G2" />
            <MatSample tint="oklch(0.32 0.01 260 / 0.30)"  label="G3" />
          </div>
        </Glass>
      </div>
    </Desktop>
  );
}

function Pillar({ n, label, sub }) {
  return (
    <div>
      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-streaming)' }}>{n}</div>
      <div style={{ font: 'var(--ap-text-h2)', color: 'var(--ap-text)', marginTop: 2 }}>{label}</div>
      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 2 }}>{sub}</div>
    </div>
  );
}

function SectionLabel({ children }) {
  return (
    <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                  letterSpacing: '0.12em', textTransform: 'uppercase' }}>
      {children}
    </div>
  );
}

function StateSwatch({ state, name, hex }) {
  return (
    <div style={{
      padding: 10, borderRadius: 'var(--ap-r-md)',
      background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)',
      display: 'flex', alignItems: 'center', gap: 10,
    }}>
      <PulseDot state={state} size={14} />
      <div style={{ minWidth: 0 }}>
        <div style={{ font: 'var(--ap-text-h2)', color: 'var(--ap-text)' }}>{name}</div>
        <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{hex}</div>
      </div>
    </div>
  );
}

function MatSample({ tint, label }) {
  return (
    <div style={{ flex: 1, height: 56, borderRadius: 'var(--ap-r-md)', background: tint,
                  border: '0.5px solid var(--ap-hairline)', backdropFilter: 'blur(20px)',
                  display: 'flex', alignItems: 'flex-end', justifyContent: 'flex-end', padding: 6,
                  font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>
      {label}
    </div>
  );
}

Object.assign(window, { MoodBoard });
