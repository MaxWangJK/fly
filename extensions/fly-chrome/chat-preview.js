export function normalizeChatPreview(text) {
  return text.slice(0, 12000).split(/\r?\n/).map(line => line.trim()).filter(Boolean)
    .map(content => ({ content, direction: null, timestamp: null }));
}
