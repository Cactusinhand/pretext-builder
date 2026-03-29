# Pretext Templates

Ready-to-use patterns. Each template is self-contained — copy, adapt, and wire into your app.

## Table of Contents

1. [Height Prediction](#height-prediction) — virtualization, scroll anchoring
2. [Accordion](#accordion) — expand/collapse with animated height
3. [Bubble Shrinkwrap](#bubble-shrinkwrap) — tight chat bubbles
4. [Masonry](#masonry) — card layout with height prediction
5. [Multi-Column Flow](#multi-column-flow) — continuous text across columns
6. [Obstacle Routing](#obstacle-routing) — text flowing around shapes
7. [Rich Inline Content](#rich-inline-content) — text + chips/badges on one line
8. [Canvas Rendering](#canvas-rendering) — paint text lines directly
9. [Headline Fitting](#headline-fitting) — binary search for max font size
10. [Pre-Wrap Mode](#pre-wrap-mode) — textarea-like preserved whitespace
11. [Shrinkwrap Width Search](#shrinkwrap-width-search) — tightest container that preserves line count
12. [Virtual Scroll](#virtual-scroll) — visibility culling with predicted heights

---

## Height Prediction

The simplest and most common use case. Predict paragraph height without touching the DOM.

```typescript
import { prepare, layout } from '@chenglou/pretext'

// Once, after fonts load
await document.fonts.ready
const prepared = prepare(text, '16px Inter')

// On every resize (pure arithmetic, no DOM reflow)
const containerWidth = container.getBoundingClientRect().width
const { height, lineCount } = layout(prepared, containerWidth, 24)
container.style.height = `${height}px`
```

Use this for: virtualized lists, scroll position anchoring, preventing layout shift, pre-sizing containers.

---

## Accordion

Expand/collapse sections where the expanded height comes from Pretext.

```typescript
import { prepare, layout } from '@chenglou/pretext'

interface Section {
  title: string
  text: string
  prepared: PreparedText
}

// Prepare all sections upfront
await document.fonts.ready
const font = '16px Inter'
const lineHeight = 24
const sections: Section[] = items.map(item => ({
  ...item,
  prepared: prepare(item.text, font),
}))

// On toggle or resize
function updateSection(section: Section, el: HTMLElement, expanded: boolean) {
  if (expanded) {
    const textWidth = el.getBoundingClientRect().width - paddingX * 2
    const { height } = layout(section.prepared, textWidth, lineHeight)
    el.style.height = `${height + paddingY * 2}px`
  } else {
    el.style.height = '0px'
  }
}
// CSS handles the transition: `transition: height 0.3s ease`
```

---

## Bubble Shrinkwrap

Chat bubbles that wrap to the tightest width preserving the same line count.

```typescript
import { prepareWithSegments, walkLineRanges, layout } from '@chenglou/pretext'

function findTightWidth(prepared: PreparedTextWithSegments, maxWidth: number): number {
  // Get natural line count at max width
  let naturalLines = 0
  walkLineRanges(prepared, maxWidth, () => { naturalLines++ })
  if (naturalLines <= 1) {
    // Single line: return exact text width
    let w = 0
    walkLineRanges(prepared, maxWidth, line => { w = line.width })
    return Math.ceil(w)
  }

  // Binary search for narrowest width that keeps the same line count
  let lo = 1, hi = maxWidth, best = maxWidth
  while (lo <= hi) {
    const mid = (lo + hi) >>> 1
    let lines = 0
    walkLineRanges(prepared, mid, () => { lines++ })
    if (lines <= naturalLines) {
      best = mid
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  return best
}

// Usage
await document.fonts.ready
const prepared = prepareWithSegments(messageText, '15px Inter')
const chatWidth = chatContainer.getBoundingClientRect().width
const maxBubbleWidth = chatWidth * 0.75
const tightWidth = findTightWidth(prepared, maxBubbleWidth)
bubbleEl.style.width = `${tightWidth}px`
```

---

## Masonry

Card layout where height prediction replaces DOM measurement.

```typescript
import { prepare, layout } from '@chenglou/pretext'

interface Card {
  text: string
  prepared: PreparedText
}

await document.fonts.ready
const font = '14px Inter'
const lineHeight = 20
const cardPadding = 16
const gap = 12

const cards: Card[] = texts.map(text => ({ text, prepared: prepare(text, font) }))

function computeMasonry(viewportWidth: number) {
  const colCount = Math.max(1, Math.floor((viewportWidth + gap) / (280 + gap)))
  const colWidth = (viewportWidth - (colCount + 1) * gap) / colCount
  const textWidth = colWidth - cardPadding * 2
  const colHeights = new Array(colCount).fill(gap)

  return cards.map((card, i) => {
    // Find shortest column
    const col = colHeights.indexOf(Math.min(...colHeights))
    const { height: textHeight } = layout(card.prepared, textWidth, lineHeight)
    const cardHeight = textHeight + cardPadding * 2
    const pos = {
      x: gap + col * (colWidth + gap),
      y: colHeights[col],
      w: colWidth,
      h: cardHeight,
    }
    colHeights[col] += cardHeight + gap
    return pos
  })
}
```

---

## Multi-Column Flow

Continuous text flowing across two or more columns using cursor handoff.

```typescript
import { prepareWithSegments, layoutNextLine, type LayoutCursor } from '@chenglou/pretext'

await document.fonts.ready
const prepared = prepareWithSegments(articleText, '16px Georgia')
const lineHeight = 26

interface PositionedLine { x: number; y: number; text: string; width: number }

function layoutColumns(
  columnRects: Array<{ x: number; y: number; width: number; height: number }>,
): PositionedLine[] {
  const lines: PositionedLine[] = []
  let cursor: LayoutCursor = { segmentIndex: 0, graphemeIndex: 0 }

  for (const col of columnRects) {
    let y = col.y
    while (y + lineHeight <= col.y + col.height) {
      const line = layoutNextLine(prepared, cursor, col.width)
      if (line === null) return lines // text exhausted
      lines.push({ x: col.x, y, text: line.text, width: line.width })
      cursor = line.end
      y += lineHeight
    }
  }
  return lines
}

// Render to DOM
const positioned = layoutColumns([
  { x: 0, y: 0, width: 320, height: 600 },
  { x: 340, y: 0, width: 320, height: 600 },
])
positioned.forEach(line => {
  const el = document.createElement('div')
  el.textContent = line.text
  el.style.cssText = `position:absolute;left:${line.x}px;top:${line.y}px;white-space:nowrap`
  container.appendChild(el)
})
```

---

## Obstacle Routing

Text flows around arbitrary blocked regions (images, pull quotes, logos).

```typescript
import { prepareWithSegments, layoutNextLine, type LayoutCursor } from '@chenglou/pretext'

interface Obstacle { x: number; y: number; width: number; height: number }

// Carve available text slots from a line band
function carveSlots(
  lineLeft: number, lineRight: number,
  obstacles: Obstacle[], bandTop: number, bandBottom: number,
): Array<{ left: number; right: number }> {
  // Collect blocked intervals
  const blocked: Array<{ left: number; right: number }> = []
  for (const obs of obstacles) {
    if (bandBottom > obs.y && bandTop < obs.y + obs.height) {
      blocked.push({ left: obs.x, right: obs.x + obs.width })
    }
  }
  blocked.sort((a, b) => a.left - b.left)

  // Subtract blocked from full line width
  const slots: Array<{ left: number; right: number }> = []
  let edge = lineLeft
  for (const b of blocked) {
    if (b.left > edge) slots.push({ left: edge, right: b.left })
    edge = Math.max(edge, b.right)
  }
  if (edge < lineRight) slots.push({ left: edge, right: lineRight })
  return slots
}

function layoutWithObstacles(
  prepared: PreparedTextWithSegments,
  regionX: number, regionY: number, regionW: number, regionH: number,
  lineHeight: number, obstacles: Obstacle[],
): PositionedLine[] {
  const lines: PositionedLine[] = []
  let cursor: LayoutCursor = { segmentIndex: 0, graphemeIndex: 0 }
  let y = regionY

  while (y + lineHeight <= regionY + regionH) {
    const slots = carveSlots(regionX, regionX + regionW, obstacles, y, y + lineHeight)

    for (const slot of slots) {
      const slotWidth = slot.right - slot.left
      if (slotWidth < 20) continue // skip tiny gaps
      const line = layoutNextLine(prepared, cursor, slotWidth)
      if (line === null) return lines
      lines.push({ x: slot.left, y, text: line.text, width: line.width })
      cursor = line.end
    }

    y += lineHeight
  }
  return lines
}
```

---

## Rich Inline Content

Mixed text spans and fixed-width items (chips, badges, icons) on the same line.

```typescript
import { prepareWithSegments, layoutNextLine, type LayoutCursor } from '@chenglou/pretext'

type InlineItem =
  | { kind: 'text'; prepared: PreparedTextWithSegments; font: string }
  | { kind: 'chip'; label: string; width: number; className: string }

interface LineFragment { text: string; className: string; leadingGap: number }

const LINE_START: LayoutCursor = { segmentIndex: 0, graphemeIndex: 0 }
const UNBOUNDED = 99999

function layoutRichLine(items: InlineItem[], maxWidth: number): LineFragment[][] {
  const lines: LineFragment[][] = []
  let itemIdx = 0
  let textCursor: LayoutCursor | null = null

  while (itemIdx < items.length) {
    const frags: LineFragment[] = []
    let used = 0

    while (itemIdx < items.length) {
      const item = items[itemIdx]!
      const gap = frags.length > 0 ? 4 : 0 // inter-item spacing

      if (item.kind === 'chip') {
        if (frags.length > 0 && gap + item.width > maxWidth - used) break
        frags.push({ text: item.label, className: item.className, leadingGap: gap })
        used += gap + item.width
        itemIdx++
        textCursor = null
      } else {
        const start = textCursor ?? LINE_START
        const available = maxWidth - used - gap
        if (available < 10 && frags.length > 0) break

        const line = layoutNextLine(item.prepared, start, Math.max(1, available))
        if (line === null) { itemIdx++; textCursor = null; continue }

        frags.push({ text: line.text, className: 'text', leadingGap: gap })
        used += gap + line.width

        // Check if text item is exhausted
        const wholeText = layoutNextLine(item.prepared, line.end, UNBOUNDED)
        if (wholeText === null) { itemIdx++; textCursor = null }
        else { textCursor = line.end; break } // continue on next line
      }
    }
    if (frags.length === 0) break
    lines.push(frags)
  }
  return lines
}
```

---

## Canvas Rendering

Paint text lines directly to a canvas element.

```typescript
import { prepareWithSegments, layoutWithLines } from '@chenglou/pretext'

const canvas = document.querySelector('canvas')!
const ctx = canvas.getContext('2d')!
const font = '18px Georgia'
const lineHeight = 28

await document.fonts.ready
const prepared = prepareWithSegments(text, font)
const { lines } = layoutWithLines(prepared, canvas.width, lineHeight)

ctx.font = font
ctx.fillStyle = '#222'
ctx.textBaseline = 'top'
for (let i = 0; i < lines.length; i++) {
  ctx.fillText(lines[i].text, 0, i * lineHeight)
}
```

For variable-width canvas (e.g. text in a non-rectangular region), use `layoutNextLine()` instead.

---

## Headline Fitting

Binary search for the largest font size where no word breaks mid-word.

```typescript
import { prepareWithSegments, walkLineRanges } from '@chenglou/pretext'

function fitHeadline(text: string, maxWidth: number, fontFamily: string, minSize = 16, maxSize = 96): number {
  let lo = minSize, hi = maxSize, best = minSize

  while (lo <= hi) {
    const size = Math.floor((lo + hi) / 2)
    const font = `700 ${size}px ${fontFamily}`
    const prepared = prepareWithSegments(text, font)

    let breaksWord = false
    walkLineRanges(prepared, maxWidth, line => {
      // graphemeIndex !== 0 means a word was split mid-grapheme
      if (line.end.graphemeIndex !== 0) breaksWord = true
    })

    if (!breaksWord) {
      best = size
      lo = size + 1
    } else {
      hi = size - 1
    }
  }
  return best
}

// Usage
const fontSize = fitHeadline('Breaking News: AI Ships Text Layout', containerWidth, '"Helvetica Neue"')
```

---

## Pre-Wrap Mode

For textarea-like content where spaces, tabs, and newlines are preserved.

```typescript
import { prepare, layout, prepareWithSegments, layoutWithLines } from '@chenglou/pretext'

// Fast path: just height
const prepared = prepare(textareaValue, '14px monospace', { whiteSpace: 'pre-wrap' })
const { height } = layout(prepared, textareaWidth, 20)
textarea.style.height = `${height}px` // auto-resize textarea

// Rich path: render lines
const preparedRich = prepareWithSegments(textareaValue, '14px monospace', { whiteSpace: 'pre-wrap' })
const { lines } = layoutWithLines(preparedRich, editorWidth, 20)
// lines preserve original whitespace and break at \n
```

---

## Shrinkwrap Width Search

Find the narrowest container width that still fits the text in N lines. Useful for balanced text, responsive labels, tooltip sizing.

```typescript
import { prepareWithSegments, walkLineRanges } from '@chenglou/pretext'

function shrinkwrapWidth(prepared: PreparedTextWithSegments, maxWidth: number, targetLines?: number): number {
  // Get natural metrics
  let naturalLines = 0
  let maxLineWidth = 0
  walkLineRanges(prepared, maxWidth, line => {
    naturalLines++
    if (line.width > maxLineWidth) maxLineWidth = line.width
  })

  const target = targetLines ?? naturalLines

  // Binary search
  let lo = 1, hi = Math.ceil(maxLineWidth), best = hi
  while (lo <= hi) {
    const mid = (lo + hi) >>> 1
    let lines = 0
    walkLineRanges(prepared, mid, () => { lines++ })
    if (lines <= target) {
      best = mid
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  return best
}
```

---

## Virtual Scroll

Visibility culling: only materialize cards/rows visible in the viewport.

```typescript
import { prepare, layout } from '@chenglou/pretext'

interface VirtualItem {
  text: string
  prepared: PreparedText
  y: number
  height: number
}

// Precompute all positions (fast: layout is ~0.0002ms each)
await document.fonts.ready
const font = '14px Inter'
const lineHeight = 20
const itemPadding = 12

let y = 0
const items: VirtualItem[] = texts.map(text => {
  const prepared = prepare(text, font)
  const { height: textHeight } = layout(prepared, containerWidth, lineHeight)
  const height = textHeight + itemPadding * 2
  const item = { text, prepared, y, height }
  y += height
  return item
})

const totalHeight = y
scrollContainer.style.height = `${totalHeight}px`

// On scroll: render only visible items
function renderVisible(scrollTop: number, viewportHeight: number) {
  const viewTop = scrollTop - 200  // buffer
  const viewBottom = scrollTop + viewportHeight + 200

  for (const item of items) {
    const visible = item.y + item.height > viewTop && item.y < viewBottom
    if (visible) materializeItem(item)
    else dematerializeItem(item)
  }
}
```
