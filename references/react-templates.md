# React Templates & Patterns

These templates handle React-specific edge cases: async font loading, zero-width initial renders, ResizeObserver updates, and `useEffect`/`useMemo` caching.

## 1. Height Prediction (Virtual List Item)

For accurate height calculation before rendering, perfect for virtual scrolls.

```tsx
import React, { useEffect, useMemo, useState, useRef } from 'react';
import { prepare, layout, PreparedText } from '@chenglou/pretext';

interface VirtualItemProps {
  text: string;
  font?: string;
  lineHeight?: number;
}

export function VirtualItem({ text, font = '16px Inter', lineHeight = 24 }: VirtualItemProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const [containerWidth, setContainerWidth] = useState<number>(0);
  const [fontsLoaded, setFontsLoaded] = useState(false);

  // 1. Wait for fonts to avoid incorrect measurements
  useEffect(() => {
    document.fonts.ready.then(() => setFontsLoaded(true));
  }, []);

  // 2. Track container width via ResizeObserver
  useEffect(() => {
    if (!containerRef.current) return;
    const observer = new ResizeObserver((entries) => {
      // Use borderBoxSize for precision, fallback to contentRect
      const width = entries[0]?.borderBoxSize?.[0]?.inlineSize ?? entries[0]?.contentRect.width ?? 0;
      if (width > 0) setContainerWidth(width);
    });
    observer.observe(containerRef.current);
    return () => observer.disconnect();
  }, []);

  // 3. Prepare once (or when text/font changes)
  const prepared = useMemo<PreparedText | null>(() => {
    if (!fontsLoaded || !text) return null;
    return prepare(text, font);
  }, [text, font, fontsLoaded]);

  // 4. Layout (pure arithmetic, highly performant on resize)
  const layoutHeight = useMemo(() => {
    if (!prepared || containerWidth === 0) return 0; // Return 0 until we have a real width
    const { height } = layout(prepared, containerWidth, lineHeight);
    return height;
  }, [prepared, containerWidth, lineHeight]);

  return (
    <div 
      ref={containerRef} 
      style={{ height: layoutHeight > 0 ? `${layoutHeight}px` : 'auto', overflow: 'hidden' }}
    >
      {/* Optional: Only render text once height is calculated to avoid layout shift */}
      {layoutHeight > 0 ? text : null}
    </div>
  );
}
```

## 2. useShrinkwrap Width Hook

Calculates the narrowest container width without breaking the natural line count.

```tsx
import { useState, useEffect, useMemo } from 'react';
import { prepareWithSegments, walkLineRanges } from '@chenglou/pretext';

export function useShrinkwrapWidth(text: string, maxWidth: number, font: string) {
  const [fontsLoaded, setFontsLoaded] = useState(false);

  useEffect(() => {
    document.fonts.ready.then(() => setFontsLoaded(true));
  }, []);

  return useMemo(() => {
    // Edge cases: No text, zero width, or fonts not loaded
    if (!text || maxWidth <= 0 || !fontsLoaded) return 0;

    const prepared = prepareWithSegments(text, font);
    
    // Natural metrics
    let naturalLines = 0;
    walkLineRanges(prepared, maxWidth, () => { naturalLines++; });
    
    // Binary search for narrowest
    let lo = 1, hi = maxWidth, best = maxWidth;
    while (lo <= hi) {
      const mid = (lo + hi) >>> 1;
      let lines = 0;
      walkLineRanges(prepared, mid, () => { lines++; });
      if (lines <= naturalLines) {
        best = mid;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    return best;
  }, [text, maxWidth, font, fontsLoaded]);
}
```

## 3. Canvas Text Renderer

Paints lines onto a canvas, re-rendering automatically strictly on resize or content change.

```tsx
import React, { useRef, useEffect, useState, useMemo } from 'react';
import { prepareWithSegments, layoutWithLines } from '@chenglou/pretext';

export function CanvasText({ text, font, lineHeight = 24 }: { text: string; font: string; lineHeight?: number }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const containerRef = useRef<HTMLDivElement>(null);
  
  const [width, setWidth] = useState(0);
  const [fontsReady, setFontsReady] = useState(false);

  // Load fonts
  useEffect(() => {
    document.fonts.ready.then(() => setFontsReady(true));
  }, []);

  // ResizeObserver for canvas wrapper
  useEffect(() => {
    if (!containerRef.current) return;
    const observer = new ResizeObserver(entries => {
      const rect = entries[0]?.contentRect;
      if (rect && rect.width > 0) setWidth(rect.width);
    });
    observer.observe(containerRef.current);
    return () => observer.disconnect();
  }, []);

  // Prepare Phase
  const prepared = useMemo(() => {
    if (!text || !fontsReady) return null;
    return prepareWithSegments(text, font);
  }, [text, font, fontsReady]);

  // Render Effect
  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas || !prepared || width === 0) return;

    // Fast layout phase
    const { height, lines } = layoutWithLines(prepared, width, lineHeight);

    // High DPI scaling
    const dpr = window.devicePixelRatio || 1;
    canvas.width = width * dpr;
    canvas.height = height * dpr;
    canvas.style.width = width + 'px';
    canvas.style.height = height + 'px';

    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    
    ctx.scale(dpr, dpr);
    ctx.font = font;
    ctx.fillStyle = '#000'; // Or pass as prop
    ctx.textBaseline = 'top';
    ctx.clearRect(0, 0, width, height);

    // Render lines
    lines.forEach((line, i) => {
      ctx.fillText(line.text, 0, i * lineHeight);
    });
  }, [prepared, width, font, lineHeight]);

  return (
    <div ref={containerRef} style={{ width: '100%', minHeight: lineHeight }}>
      <canvas ref={canvasRef} />
    </div>
  );
}
```
