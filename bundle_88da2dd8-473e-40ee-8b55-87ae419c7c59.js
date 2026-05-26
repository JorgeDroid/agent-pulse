// Token sheet + motion notes for engineer handoff.

function TokenSheet() {
  return (
    <Desktop hint="Hand-off · color, type, spacing">
      <div style={{ position: 'absolute', inset: 24, display: 'grid',
                    gridTemplateColumns: '1fr 1fr', gridTemplateRows: 'auto 1fr', gap: 16 }}>
        <Glass style={{ gridColumn: '1 / 3', padding: 18, display: 'flex',
                        alignItems: 'center', justifyContent: 'space-between' }}>
          <div>
            <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                          letterSpacing: '0.12em', textTransform: 'uppercase' }}>Engineering hand-off</div>
            <div style={{ font: 'var(--ap-text-display)', letterSpacing: '-0.02em', marginTop: 4 }}>
              Tokens
            </div>
          </div>
          <div style={{ display: 'flex', gap: 8 }}>
            <Pill>SwiftUI · Color + Font extensions</Pill>
            <Pill>CSS · custom properties</Pill>
          </div>
        </Glass>

        {/* Color tokens */}
        <Glass style={{ padding: 18, overflow: 'auto' }} className="ap-noscroll">
          <SectionLabel>Color</SectionLabel>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 4, marginTop: 10 }}>
            <TokenRow swatch="oklch(0.16 0.02 260)" name="ink/0"            usage="App background" code="Color.ink0" />
            <TokenRow swatch="oklch(0.22 0.008 260 / 0.55)" name="glass/1"  usage="Primary panels" code=".material(.glass1)" />
            <TokenRow swatch="oklch(0.26 0.008 260 / 0.42)" name="glass/2"  usage="Nested fills" code=".material(.glass2)" />
            <TokenRow swatch="oklch(0.32 0.01 260 / 0.30)" name="glass/3"   usage="Hover wash" code=".material(.glass3)" />
            <Divider />
            <TokenRow swatch="oklch(0.96 0.005 80)" name="text/primary"     usage="Body, headings" code="Color.text" />
            <TokenRow swatch="oklch(0.78 0.01 260)" name="text/secondary"   usage="Labels, captions" code="Color.text2" />
            <TokenRow swatch="oklch(0.58 0.012 260)" name="text/tertiary"   usage="Metadata, paths" code="Color.text3" />
            <Divider />
            <TokenRow swatch="oklch(0.62 0.018 260)" name="state/idle"      usage="Dormant agent" code="Color.idle" />
            <TokenRow swatch="oklch(0.74 0.05 220)"  name="state/quiet"     usage="Connected but silent" code="Color.quiet" />
            <TokenRow swatch="oklch(0.80 0.16 165)"  name="state/streaming" usage="Live output" code="Color.streaming" />
            <TokenRow swatch="oklch(0.82 0.16 75)"   name="state/approval"  usage="Needs user input" code="Color.approval" />
            <TokenRow swatch="oklch(0.72 0.18 25)"   name="state/error"     usage="Failure (rare)" code="Color.error" />
          </div>
        </Glass>

        {/* Type + spacing + radius */}
        <Glass style={{ padding: 18, overflow: 'auto', display: 'flex',
                        flexDirection: 'column', gap: 18 }} className="ap-noscroll">
          <div>
            <SectionLabel>Type</SectionLabel>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginTop: 10 }}>
              <TypeRow style={{ font: 'var(--ap-text-display)' }} name="display/28" use="Page titles" />
              <TypeRow style={{ font: 'var(--ap-text-h1)' }}      name="h1/20"      use="Card titles, sheet headers" />
              <TypeRow style={{ font: 'var(--ap-text-h2)' }}      name="h2/15"      use="Row titles, buttons" />
              <TypeRow style={{ font: 'var(--ap-text-body)' }}    name="body/13"    use="Default UI text" />
              <TypeRow style={{ font: 'var(--ap-text-small)' }}   name="small/11"   use="Captions, footnotes" />
              <TypeRow style={{ font: 'var(--ap-text-meta)' }}    name="meta/10.5"  use="Section labels, paths" />
              <TypeRow style={{ font: 'var(--ap-text-code)' }}    name="code/12"    use="Terminal, code blocks" />
            </div>
          </div>

          <div>
            <SectionLabel>Spacing · Radius · Shadow</SectionLabel>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14, marginTop: 10 }}>
              <div>
                <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>Spacing scale (px)</div>
                <div style={{ display: 'flex', gap: 4, marginTop: 6 }}>
                  {[4, 8, 12, 16, 24, 32, 48].map((v) => (
                    <div key={v} style={{ flex: 1, textAlign: 'center' }}>
                      <div style={{ height: 36, position: 'relative',
                                    background: 'var(--ap-glass-2)', borderRadius: 4,
                                    display: 'flex', alignItems: 'flex-end', justifyContent: 'center' }}>
                        <div style={{ width: v, height: 4, background: 'var(--ap-streaming)', borderRadius: 1 }} />
                      </div>
                      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 4 }}>{v}</div>
                    </div>
                  ))}
                </div>
              </div>
              <div>
                <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>Radius</div>
                <div style={{ display: 'flex', gap: 8, marginTop: 6, alignItems: 'flex-end' }}>
                  {[
                    { v: 6,  n: 'sm' }, { v: 10, n: 'md' }, { v: 14, n: 'lg' }, { v: 20, n: 'xl' }, { v: 999, n: 'pill' },
                  ].map(({v, n}) => (
                    <div key={n} style={{ textAlign: 'center' }}>
                      <div style={{ width: 36, height: 36, borderRadius: v,
                                    background: 'var(--ap-glass-2)',
                                    border: '0.5px solid var(--ap-hairline)' }} />
                      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 4 }}>{n}</div>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>

          <div>
            <SectionLabel>Iconography</SectionLabel>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 14, marginTop: 10, color: 'var(--ap-text-2)' }}>
              {[
                ['Folder', <IconFolder size={18} />],
                ['Terminal', <IconTerminal size={18} />],
                ['Question', <IconQuestion size={18} />],
                ['Shield', <IconShield size={18} />],
                ['Key', <IconKey size={18} />],
                ['Eye', <IconEye size={18} />],
                ['Bolt', <IconBolt size={18} />],
                ['Activity', <IconActivity size={18} />],
                ['Alert', <IconAlert size={18} />],
              ].map(([n, ico]) => (
                <div key={n} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4 }}>
                  <div style={{ width: 36, height: 36, borderRadius: 8, display: 'flex',
                                alignItems: 'center', justifyContent: 'center',
                                background: 'var(--ap-glass-2)',
                                border: '0.5px solid var(--ap-hairline)' }}>{ico}</div>
                  <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{n}</div>
                </div>
              ))}
            </div>
            <p style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 8 }}>
              1.25-stroke geometric primitives.  Substitute SF Symbols 1:1 at runtime
              (folder.fill, terminal, questionmark.circle, lock.shield, …) so the app
              feels native on macOS Tahoe.
            </p>
          </div>
        </Glass>
      </div>
    </Desktop>
  );
}

function TokenRow({ swatch, name, usage, code }) {
  return (
    <div style={{ display: 'grid', gridTemplateColumns: '24px 1fr 1fr', gap: 12, alignItems: 'center',
                  padding: '4px 0' }}>
      <span style={{ width: 22, height: 22, borderRadius: 6, background: swatch,
                     border: '0.5px solid var(--ap-hairline)',
                     boxShadow: '0 0 0 1px oklch(0 0 0 / 0.2) inset' }} />
      <div>
        <div style={{ font: 'var(--ap-text-h2)' }}>{name}</div>
        <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{usage}</div>
      </div>
      <div style={{ font: 'var(--ap-text-code)', color: 'var(--ap-text-2)', textAlign: 'right' }}>{code}</div>
    </div>
  );
}

function TypeRow({ style: typoStyle, name, use }) {
  return (
    <div style={{ display: 'grid', gridTemplateColumns: '90px 1fr auto', gap: 12, alignItems: 'baseline' }}>
      <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{name}</span>
      <span style={{ ...typoStyle, color: 'var(--ap-text)', overflow: 'hidden',
                     textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>The pulse breathes calmly.</span>
      <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{use}</span>
    </div>
  );
}

function Divider() {
  return <div style={{ height: 0.5, background: 'var(--ap-divider)', margin: '8px 0' }} />;
}

function Pill({ children }) {
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', padding: '4px 10px',
      borderRadius: 'var(--ap-r-pill)', background: 'var(--ap-glass-2)',
      border: '0.5px solid var(--ap-hairline)',
      font: 'var(--ap-text-meta)', color: 'var(--ap-text-2)',
    }}>{children}</span>
  );
}

// ---------------------------------------------------------------------------
// Motion notes — visual timeline for the three signature transitions.
// ---------------------------------------------------------------------------

function MotionNotes() {
  return (
    <Desktop hint="Motion · curves, durations, intent">
      <div style={{ position: 'absolute', inset: 24, display: 'grid',
                    gridTemplateColumns: '1fr 1fr', gap: 16 }}>
        <Glass style={{ gridColumn: '1 / 3', padding: 18 }}>
          <SectionLabel>Motion principles</SectionLabel>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 24, marginTop: 10 }}>
            <MotionPrinciple n="01" title="Breathe, don't blink"
              body="Idle states use long, decelerated oscillations. Anything below 2s reads as nervous." />
            <MotionPrinciple n="02" title="Decel into rest"
              body="Use cubic-bezier(.2,.7,.2,1) for entries; the user's eye lands gently on the final state." />
            <MotionPrinciple n="03" title="One urgent pulse"
              body="Approval is the only state allowed to pulse <1.5s. Reserve the urgency for when it's earned." />
          </div>
        </Glass>

        <MotionTimeline
          title="Breathing pulse"
          subtitle="Streaming dots · loading rings · live indicators"
          duration="2.6s · loop · cubic-bezier(.2,.7,.2,1)"
          frames={[
            { label: '0%',  scale: 0.96, opacity: 0.55 },
            { label: '25%', scale: 1.0,  opacity: 0.75 },
            { label: '50%', scale: 1.04, opacity: 1.0  },
            { label: '75%', scale: 1.0,  opacity: 0.75 },
            { label: '100%',scale: 0.96, opacity: 0.55 },
          ]}
          color="var(--ap-streaming)"
        />

        <MotionTimeline
          title="Approval beacon"
          subtitle="Dot becomes a heartbeat when input is required"
          duration="1.4s · loop · ease-out (with emitted ring)"
          frames={[
            { label: '0%',  scale: 1.0,  opacity: 0.7 },
            { label: '20%', scale: 1.18, opacity: 1.0, ring: true },
            { label: '50%', scale: 1.0,  opacity: 0.8 },
            { label: '70%', scale: 1.12, opacity: 0.95 },
            { label: '100%',scale: 1.0,  opacity: 0.7 },
          ]}
          color="var(--ap-approval)"
        />

        <Glass style={{ gridColumn: '1 / 3', padding: 18 }}>
          <SectionLabel>Transition recipes</SectionLabel>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 16, marginTop: 10 }}>
            <Recipe
              title="Widget · agent appears"
              steps={[
                'Dot fades in @ opacity 0→1',
                'Scale 0.6→1.0 over 220ms',
                'cubic-bezier(.18,.9,.22,1.1) — tiny overshoot',
                'Glass pebble flexes height by ~26px',
              ]}
            />
            <Recipe
              title="Approval card · open"
              steps={[
                'Originating dot brightens (60ms)',
                'Card scales 0.96→1, opacity 0→1 (220ms)',
                'Arrow tip slides from dot to anchor',
                'First option button gets focus ring',
              ]}
            />
            <Recipe
              title="Approval card · answered"
              steps={[
                'Chosen option fills (140ms)',
                'Card lifts +4px and fades out (180ms)',
                'Originating dot returns to streaming',
                'Brief mint flash on the agent\'s row',
              ]}
            />
          </div>
        </Glass>
      </div>
    </Desktop>
  );
}

function MotionPrinciple({ n, title, body }) {
  return (
    <div>
      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-streaming)' }}>{n}</div>
      <div style={{ font: 'var(--ap-text-h2)', marginTop: 4 }}>{title}</div>
      <div style={{ font: 'var(--ap-text-small)', color: 'var(--ap-text-2)', marginTop: 4 }}>{body}</div>
    </div>
  );
}

function MotionTimeline({ title, subtitle, duration, frames, color }) {
  return (
    <Glass style={{ padding: 18, display: 'flex', flexDirection: 'column', gap: 14 }}>
      <header>
        <div style={{ font: 'var(--ap-text-h1)', letterSpacing: '-0.01em' }}>{title}</div>
        <div style={{ font: 'var(--ap-text-small)', color: 'var(--ap-text-2)' }}>{subtitle}</div>
        <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 4 }}>{duration}</div>
      </header>
      <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between',
                    background: 'oklch(0 0 0 / 0.25)', borderRadius: 'var(--ap-r-md)',
                    padding: '18px 16px', minHeight: 120 }}>
        {frames.map((f, i) => (
          <div key={i} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10 }}>
            <div style={{ position: 'relative', height: 60, display: 'flex',
                          alignItems: 'center', justifyContent: 'center' }}>
              {f.ring && (
                <span style={{ position: 'absolute', width: 32, height: 32, borderRadius: '50%',
                               border: `1px solid ${color}`, opacity: 0.6 }} />
              )}
              <span style={{ width: 14, height: 14, borderRadius: '50%', background: color,
                             transform: `scale(${f.scale})`, opacity: f.opacity,
                             boxShadow: `0 0 14px ${color}` }} />
            </div>
            <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{f.label}</div>
          </div>
        ))}
      </div>
    </Glass>
  );
}

function Recipe({ title, steps }) {
  return (
    <div style={{ padding: 14, borderRadius: 'var(--ap-r-md)',
                  background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)' }}>
      <div style={{ font: 'var(--ap-text-h2)' }}>{title}</div>
      <ol style={{ margin: '8px 0 0', padding: 0, listStyle: 'none',
                   display: 'flex', flexDirection: 'column', gap: 6 }}>
        {steps.map((s, i) => (
          <li key={i} style={{ display: 'flex', gap: 8, font: 'var(--ap-text-small)', color: 'var(--ap-text-2)' }}>
            <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-streaming)',
                           minWidth: 12 }}>{String(i + 1).padStart(2, '0')}</span>
            <span>{s}</span>
          </li>
        ))}
      </ol>
    </div>
  );
}

Object.assign(window, { TokenSheet, MotionNotes });
