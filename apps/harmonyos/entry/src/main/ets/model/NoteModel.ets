export interface Note {
  id: number; title: string; content: string; tags: string
  pinned: number; createdAt: number; updatedAt: number
  type: string  // 'note' | 'card'
  cardStyle: string  // JSON string of card visual settings, empty for notes
}
export interface CreateNoteParams { title: string; content: string; tags?: string; pinned?: number; type?: string; cardStyle?: string }
export interface UpdateNoteParams { title?: string; content?: string; tags?: string; pinned?: number; type?: string; cardStyle?: string }

export class NoteListItem {
  id: number = 0; title: string = ''; summary: string = ''; createdAt: number = 0; pinned: number = 0; tags: string = ''; type: string = 'note'; cardStyle: string = ''
  static fromNote(note: Note): NoteListItem {
    const item = new NoteListItem()
    item.id = note.id; item.title = note.title
    const plainText = note.content.replace(/[#*`>\-\[\]()!_~]/g, '').trim()
    item.summary = plainText.length > 100 ? plainText.substring(0, 100) + '...' : plainText
    item.createdAt = note.createdAt; item.pinned = note.pinned
    item.tags = note.tags; item.type = note.type || 'note'; item.cardStyle = note.cardStyle || ''
    return item
  }
  formatDate(): string {
    const date = new Date(this.createdAt); const now = new Date()
    const diff = now.getTime() - date.getTime()
    const minutes = Math.floor(diff / 60000); const hours = Math.floor(diff / 3600000); const days = Math.floor(diff / 86400000)
    if (minutes < 1) return '刚刚'
    if (minutes < 60) return `${minutes}分钟前`
    if (hours < 24) return `${hours}小时前`
    if (days < 7) return `${days}天前`
    return `${date.getFullYear()}-${String(date.getMonth()+1).padStart(2,'0')}-${String(date.getDate()).padStart(2,'0')}`
  }
}
