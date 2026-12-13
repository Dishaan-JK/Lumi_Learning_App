import { fireEvent, render, screen } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'
import { AskDoubt } from './AskDoubt'

describe('Ask doubt selection', () => {
  it('offers selected workspace text and sends the exact passage and heading', () => {
    const ask = vi.fn()
    render(<><section className="workspace-content"><article className="course-page"><h1>Fractions</h1><p>One quarter is one of four equal pieces.</p></article></section><AskDoubt onAsk={ask} /></>)
    const paragraph = screen.getByText('One quarter is one of four equal pieces.')
    const range = document.createRange()
    range.selectNodeContents(paragraph)
    Object.defineProperty(range, 'getBoundingClientRect', { value: () => ({ left: 100, top: 100, width: 200, height: 20 }) })
    const selection = window.getSelection()!
    selection.removeAllRanges()
    selection.addRange(range)
    fireEvent.mouseUp(paragraph)
    const button = screen.getByRole('button', { name: 'Ask doubt' })
    fireEvent.mouseDown(button)
    fireEvent.click(button)
    expect(ask).toHaveBeenCalledWith('One quarter is one of four equal pieces.', 'Fractions')
    expect(screen.queryByRole('button', { name: 'Ask doubt' })).not.toBeInTheDocument()
  })
})
