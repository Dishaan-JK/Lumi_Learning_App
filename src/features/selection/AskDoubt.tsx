import { useEffect, useState } from 'react'

interface SelectionState { text: string; x: number; y: number; context: string }

/** Offer an explanation for text selected in the workspace, outside chat. */
export function AskDoubt({ onAsk }: { onAsk: (text: string, context: string) => void }) {
  const [selection, setSelection] = useState<SelectionState | null>(null)
  useEffect(() => {
    function update() {
      const workspace = document.querySelector('.workspace-content')
      const active = document.activeElement
      let text = ''
      let rect: DOMRect | undefined
      let source: Element | null = null
      if (active instanceof HTMLTextAreaElement && workspace?.contains(active) && active.selectionStart !== active.selectionEnd) {
        text = active.value.slice(active.selectionStart, active.selectionEnd)
        rect = active.getBoundingClientRect()
        source = active
      } else {
        const selected = window.getSelection()
        const coachResponses = document.querySelectorAll('.coach-message.is-assistant')
        const inSameSource = selected && (Boolean(workspace?.contains(selected.anchorNode) && workspace.contains(selected.focusNode)) || [...coachResponses].some((element) => element.contains(selected.anchorNode) && element.contains(selected.focusNode)))
        if (!selected || selected.isCollapsed || !selected.rangeCount || !inSameSource) { setSelection(null); return }
        text = selected.toString()
        const range = selected.getRangeAt(0)
        rect = range.getBoundingClientRect()
        const common = range.commonAncestorContainer
        source = common instanceof Element ? common : common.parentElement
      }
      text = text.trim()
      if (!text || !rect || !source) { setSelection(null); return }
      const area = source.closest('.course-page, .editor-surface, .artifact-detail, .canvas-workspace')
      const heading = area?.querySelector('h1, h2')?.textContent?.trim() ?? ''
      setSelection({ text: text.slice(0, 4000), x: Math.max(68, Math.min(window.innerWidth - 68, rect.left + rect.width / 2)), y: Math.max(12, rect.top - 44), context: heading.slice(0, 160) })
    }
    const hide = () => setSelection(null)
    document.addEventListener('mouseup', update)
    document.addEventListener('keyup', update)
    window.addEventListener('scroll', hide, true)
    window.addEventListener('resize', hide)
    return () => { document.removeEventListener('mouseup', update); document.removeEventListener('keyup', update); window.removeEventListener('scroll', hide, true); window.removeEventListener('resize', hide) }
  }, [])
  if (!selection) return null
  return <button type="button" className="ask-doubt-selection" style={{ left: selection.x, top: selection.y }} onMouseDown={(event) => event.preventDefault()} onClick={() => { onAsk(selection.text, selection.context); setSelection(null); window.getSelection()?.removeAllRanges() }}>Ask doubt</button>
}
