import Foundation

extension ChatSession {
    // MARK: - History

    /// Prior messages with only non-empty text parts and completed tool parts (avoids `convertToModelMessages` failures).
    public nonisolated static func sanitizedHistory(_ messages: [UIMessage]) -> [UIMessage] {
        messages.compactMap { message in
            var copy = message
            copy.metadata = nil
            copy.parts = message.parts.compactMap { part in
                switch part {
                case .text(let text, _): text.isEmpty ? nil : .text(text: text, state: nil)
                case .tool(let invocation): invocation.isComplete ? .tool(invocation) : nil
                default: nil
                }
            }
            return copy.parts.isEmpty ? nil : copy
        }
    }

    // MARK: - Persistence

    func scheduleSave() {
        saveTask?.cancel()
        let clock = self.clock
        saveTask = Task { [weak self] in
            try? await clock.sleep(for: Self.saveDebounce)
            guard !Task.isCancelled, let self else { return }
            await self.storage.save(self.messages, key: self.target.storageKey)
        }
    }

    /// Saves the current transcript as soon as the task runs. A save that was cancelled before it started (by a newer
    /// save or `clear()`) is skipped: the newer one carries a fresher snapshot, and `clear()` deletes the file.
    func persistNow() {
        saveTask?.cancel()
        let snapshot = messages
        let storage = self.storage
        let key = target.storageKey
        saveTask = Task {
            guard !Task.isCancelled else { return }
            await storage.save(snapshot, key: key)
        }
    }

    /// Cancels the pending save and waits for it to finish (a save already inside `storage.save` completes).
    func cancelPendingSave() async {
        guard let task = saveTask else { return }
        task.cancel()
        await task.value
        if saveTask == task { saveTask = nil }
    }

    /// Waits for any pending save (tests).
    func flushPersistence() async {
        await saveTask?.value
    }
}
