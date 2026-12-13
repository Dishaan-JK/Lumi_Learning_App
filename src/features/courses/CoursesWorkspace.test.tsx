import { render, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { afterEach, describe, expect, it, vi } from 'vitest'
import * as api from '../../lib/lumi-api'
import { CoursesWorkspace } from './CoursesWorkspace'

afterEach(() => { vi.restoreAllMocks(); localStorage.clear() })

describe('course outline and analytics', () => {
  it('shows planned lessons and their estimated durations without marking them complete', async () => {
    vi.spyOn(api, 'getCourses').mockResolvedValue([{ id: 'course-one', title: 'Fractions', description: 'Everyday fractions', createdAt: '2026-01-01', pages: [
      { title: 'Parts', estimatedMinutes: 15, widgets: [{ type: 'text', title: 'Pizza', content: 'A slice of pizza.' }] },
      { title: 'Adding', summary: 'Add equal parts', estimatedMinutes: 20, widgets: [] },
    ] }])
    const onStudyWithAgent = vi.fn()
    render(<QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}><CoursesWorkspace onStudyWithAgent={onStudyWithAgent} /></QueryClientProvider>)
    const user = userEvent.setup()
    await user.click(await screen.findByRole('button', { name: /Fractions/ }))
    await user.click(screen.getByRole('tab', { name: 'Analytics' }))
    expect(screen.getByText('~35 min')).toBeInTheDocument()
    expect(screen.getByText('~15 min')).toBeInTheDocument()
    expect(screen.getByText('~20 min')).toBeInTheDocument()
    await user.click(screen.getByRole('button', { name: /Adding.*Planned/ }))
    expect(screen.getByText('Add equal parts')).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /Mark complete|Complete and continue/ })).not.toBeInTheDocument()
    const onPrompt = vi.fn()
    window.addEventListener('lumi:course-prompt', onPrompt)
    await user.click(screen.getByRole('button', { name: 'Ask Lumi to continue' }))
    await waitFor(() => expect(onStudyWithAgent).toHaveBeenCalled())
    expect((onPrompt.mock.calls[0][0] as CustomEvent<string>).detail).toContain('course-one')
    window.removeEventListener('lumi:course-prompt', onPrompt)
  })
})
