# Pretext API Quick Reference

## Installation

```sh
npm install @chenglou/pretext
```

## Fast path — height prediction only

```typescript
import { prepare, layout } from '@chenglou/pretext'

// One-time preparation (expensive: segmentation + canvas measurement)
const prepared: PreparedText = prepare(text, font, options?)
// text: string — the paragraph text
// font: string — canvas font format, e.g. '16px Inter', '700 24px "Helvetica Neue"'
// options?: { whiteSpace?: 'normal' | 'pre-wrap' }
//   'normal' (default): collapse whitespace, wrap at word boundaries
//   'pre-wrap': preserve spaces, tabs (\t), hard breaks (\n)

// Per-resize layout (cheap: ~0.0002ms, pure arithmetic)
const result: LayoutResult = layout(prepared, maxWidth, lineHeight)
// maxWidth: number — container width in px
// lineHeight: number — line height in px (explicit, not CSS string)
// Returns: { lineCount: number, height: number }
```

## Rich path — line details for custom rendering

```typescript
import {
  prepareWithSegments,
  layoutWithLines,
  walkLineRanges,
  layoutNextLine,
} from '@chenglou/pretext'

// Rich preparation (same cost as prepare, but exposes segments)
const prepared: PreparedTextWithSegments = prepareWithSegments(text, font, options?)

// All lines at fixed width (includes text strings)
const result: LayoutLinesResult = layoutWithLines(prepared, maxWidth, lineHeight)
// Returns: { lineCount, height, lines: LayoutLine[] }
// LayoutLine: { text: string, width: number, start: LayoutCursor, end: LayoutCursor }

// Batch geometry without text materialization (fastest rich API)
const lineCount: number = walkLineRanges(prepared, maxWidth, onLine)
// onLine: (line: LayoutLineRange) => void
// LayoutLineRange: { width: number, start: LayoutCursor, end: LayoutCursor }
// Use for: shrinkwrap binary search, aggregate width stats, line counting

// Single-line iterator (variable width per line)
const line: LayoutLine | null = layoutNextLine(prepared, start, maxWidth)
// start: LayoutCursor — where to begin (use { segmentIndex: 0, graphemeIndex: 0 } for first line)
// Returns: next line or null when text exhausted
// Pass line.end as next call's start for cursor handoff
```

## Types

```typescript
type LayoutCursor = {
  segmentIndex: number  // index in prepared segments
  graphemeIndex: number // grapheme offset within segment (0 at boundaries)
}

type LayoutResult = {
  lineCount: number
  height: number        // lineCount * lineHeight
}

type LayoutLine = {
  text: string          // e.g. 'hello world'
  width: number         // measured width in px
  start: LayoutCursor   // inclusive
  end: LayoutCursor     // exclusive
}

type LayoutLineRange = {
  width: number
  start: LayoutCursor
  end: LayoutCursor
}

type LayoutLinesResult = LayoutResult & {
  lines: LayoutLine[]
}
```

## Helpers

```typescript
import { clearCache, setLocale } from '@chenglou/pretext'

clearCache()            // release shared segment metrics cache
setLocale(locale?)      // set Intl.Segmenter locale for future prepare() calls; also clears cache
```

## Profiling (diagnostic only)

```typescript
import { profilePrepare } from '@chenglou/pretext'

const profile: PrepareProfile = profilePrepare(text, font, options?)
// Returns: { analysisMs, measureMs, totalMs, analysisSegments, preparedSegments, breakableSegments }
```

## API selection cheat sheet

| Question | Answer |
|---|---|
| Just need height/lineCount? | `prepare` + `layout` |
| Need line text for rendering? | `prepareWithSegments` + `layoutWithLines` |
| Need line widths but not text? | `prepareWithSegments` + `walkLineRanges` |
| Different width per line? | `prepareWithSegments` + `layoutNextLine` |
| Binary search for optimal width? | `prepareWithSegments` + `walkLineRanges` in a loop |
| Multi-column flow? | `prepareWithSegments` + `layoutNextLine` with cursor handoff |
| Preserved whitespace (textarea)? | Add `{ whiteSpace: 'pre-wrap' }` to prepare options |
