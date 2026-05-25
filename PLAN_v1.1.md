# 🚀 Plan de Mejora: Agent Pulse (v1.1)

Este documento detalla las optimizaciones técnicas y de diseño para mejorar la visibilidad y la experiencia de usuario (UX) en el monitoreo de agentes de Claude Code.

---

## 🎨 1. Identidad Visual y UI (El "Pulso")
* **Animación de Estado Activo:** Implementar un efecto de "halo" o pulso radial en SwiftUI para el indicador `🟢 Active`. No será un punto estático, sino un círculo con opacidad animada que simule un latido constante.
* **Estética Glassmorphism:** Aplicar `Background Materials` (`.ultraThinMaterial`) en el `FloatingPanel.swift` para que la ventana traslúcida se integre con el fondo de pantalla y el editor de código (estilo HUD de macOS).
* **Iconografía Dinámica:** Cambiar el icono de la Menu Bar (`cpu`) por uno que refleje actividad (ej. una onda de pulso) cuando el agente esté en medio de una tarea pesada.

## 🛠️ 2. Visibilidad y Legibilidad (Core de la App)
* **Syntax Highlighting en Detalle:** En `ApprovalDetailView.swift`, formatear el contenido de `tool_use.input` usando fuentes monoespaciadas y colores diferenciados para comandos Bash y rutas de archivos.
* **Timeline Inteligente:** Mejorar el `ClaudeLogMonitor.swift` para que el "Feed" no sea solo texto plano, sino una línea de tiempo visual que agrupe "Pensamiento" -> "Acción" -> "Resultado".
* **Filtros de Visibilidad:** Añadir botones rápidos en el header para ocultar/mostrar logs del sistema y enfocarse solo en las interacciones del agente.

## ⚙️ 3. Mejoras en la Lógica de Control
* **Optimización del "Warm Start":** Mantener el límite de lectura de 8KB, pero añadir un sistema de caché de sesión para que la transición entre agentes sea instantánea al cambiar de ventana.
* **Robustez en Remote Approval:** Refinar el `approve_hook.sh` para incluir un sistema de limpieza automática del archivo `.flag` en `/tmp/` si la sesión expira o el usuario cancela manualmente.
* **Alertas Críticas:** Implementar notificaciones críticas (que rompan el "No Molestar") solo para el estado `🔴 Needs Approval`, asegurando que el desarrollador no detenga su flujo de trabajo por falta de visibilidad.

## 🧪 4. Capacidades de Desarrollo (Test Mode)
* **Simulador con Velocidad Variable:** En `SimulatorManager.swift`, permitir al usuario ajustar la velocidad de reproducción del `.jsonl` (0.5x, 1x, 2x) para debugear flujos complejos de agentes rápidamente.
* **Exportación de Sesiones:** Opción para guardar una sesión de "Pulso" como un archivo de log limpio para compartir con otros miembros del equipo.

## 📦 5. Distribución y Ecosistema
* **Widget de Escritorio:** Crear un Widget pequeño para el Centro de Notificaciones que muestre el estado del último agente sin necesidad de interactuar con la Menu Bar.
* **Preparación para App Store:** Revisar que todos los accesos a archivos pasen estrictamente por el `FolderAccessManager.swift` usando Bookmarks para cumplir con las políticas de Apple en Ecuador y el resto del mundo.

---

## Implementation Progress

### ✅ Completed
- [x] Enhanced pulse/halo animation on StatusDot (radial rings, per-status speed)
- [x] Glassmorphism `.underWindowBackground` on FloatingPanel (enhanced glass)
- [x] Dynamic menu bar icon (pulse wave when active)
- [x] Variable playback speed in SimulatorManager (logic added)
- [x] Monospaced syntax highlighting in ApprovalDetailView
- [x] Critical notifications bypassing Do Not Disturb (DND Bypass)
- [x] Hook auto-cleanup on session expiry
- [x] UI for variable playback speed (buttons in Header + Floating HUD click-to-cycle)
- [x] Header visibility filters (Thinking vs Action / System vs Agent)

### 🔄 In Progress
- [x] Fix HUD FloatingPanel layout compile block by implementing `anchorTopRight()` positioning.

### 📋 Backlog
- [ ] Timeline view (Thinking → Action → Result)
- [ ] Session export
- [ ] Desktop Widget
- [ ] App Store compliance review

