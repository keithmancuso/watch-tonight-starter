import Foundation

/// Refresh policy (§5): coalesced single-flight fetches, snapshot merge that protects pending rows,
/// generation guard against mid-mutation payloads, polling, and connectivity edges.
extension ShowStore {
    /// Coalesced single-flight: a call that arrives before the fetch starts is served by that fetch; a call
    /// that arrives mid-fetch marks `refreshAgain` so one more pass runs. Both await the same run.
    public func refresh(_ reason: RefreshReason) async {
        if let task = refreshTask {
            if refreshInFlight { refreshAgain = true }
            if reason == .manual { refreshing = .manual }
            await task.value
            return
        }
        refreshRunID += 1
        let runID = refreshRunID
        let task = Task { @MainActor in
            var current = reason
            repeat {
                refreshAgain = false
                if refreshing != .manual { refreshing = current }     // manual wins the visible spinner
                refreshInFlight = true
                await performRefresh(current)
                refreshInFlight = false
                current = .afterMutation
            } while refreshAgain && !Task.isCancelled
            if refreshRunID == runID {
                refreshTask = nil
                refreshing = nil
            }
        }
        refreshTask = task
        await task.value
    }

    func performRefresh(_ reason: RefreshReason) async {
        let generationAtStart = mutationGeneration
        let baseURL = currentBaseURL
        let api = self.api
        let wantMeta = !metaDisabledThisSession
        async let showsResult = Self.fetchShows(api)
        async let metaResult = wantMeta ? Self.fetchMeta(api) : nil
        let fetched = await showsResult
        let meta = await metaResult
        guard !Task.isCancelled, baseURL == currentBaseURL else { return }

        switch meta {
        case .success(let records)?:
            serviceMeta = records
        case .failure(.notFound)?:
            metaDisabledThisSession = true       // deployed backend may lack the route (O2)
        case .failure(let error)?:
            Log.store.notice("service-meta failed (ignored): \(String(describing: error), privacy: .public)")
        case nil:
            break
        }

        switch fetched {
        case .success(let rows):
            guard generationAtStart == mutationGeneration else {
                refreshAgain = true              // a mutation landed mid-fetch; this payload is stale (D12)
                return
            }
            applySnapshot(rows, baseURL: baseURL)
        case .failure(let error):
            handleRefreshFailure(error, reason: reason)
        }
    }

    nonisolated static func fetchShows(_ api: any WatchTonightAPIClient) async -> Result<[Show], APIError> {
        do { return .success(try await api.fetchShows()) } catch { return .failure(error) }
    }

    nonisolated static func fetchMeta(_ api: any WatchTonightAPIClient) async -> Result<[ServiceMetaRecord], APIError> {
        do { return .success(try await api.fetchServiceMeta()) } catch { return .failure(error) }
    }

    /// Replaces rows except those with a pending mutation (local optimistic row wins), then reconciles.
    func applySnapshot(_ fetched: [Show], baseURL: String) {
        var merged = fetched
        if !pendingMutations.isEmpty {
            let local = Dictionary(shows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            merged = fetched.map { row in
                (pendingMutations[row.id] ?? 0) > 0 ? (local[row.id] ?? row) : row
            }
        }
        setShows(merged)
        lastRefreshedAt = clock.now
        phase = .loaded
        isShowingCachedSnapshot = false
        if let error = lastError, error.kind == .refresh || error.kind == .offline { lastError = nil }
        emit(.refreshed)
        reconcileExpectations(with: fetched)

        let snapshot = SnapshotCache.Snapshot(shows: fetched, serviceMeta: serviceMeta, savedAt: clock.now, baseURL: baseURL)
        let cache = self.cache
        Task { await cache.save(snapshot) }
    }

    /// After a successful mutation the next payload must reflect it; a silent server no-op surfaces as a failure.
    func reconcileExpectations(with fetched: [Show]) {
        guard !expectedAfterReconcile.isEmpty else { return }
        let byID = Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (id, patches) in expectedAfterReconcile {
            if (pendingMutations[id] ?? 0) > 0 { continue }     // another mutation in flight; check after it
            expectedAfterReconcile[id] = nil
            guard let row = byID[id] else { continue }
            for patch in patches.values where !row.satisfies(patch) {   // every field, not just the last one
                let error = StoreError(message: "Server did not apply the change to \(row.title).", kind: .mutation, retry: .patch(patch, showID: id))
                lastError = error
                emit(.mutationFailed(error))
            }
        }
    }

    func handleRefreshFailure(_ error: APIError, reason: RefreshReason) {
        guard error != .cancelled else { return }
        let storeError: StoreError
        if error == .offline {
            storeError = StoreError(message: "You're offline.", kind: .offline, retry: .refresh)
        } else {
            storeError = StoreError(message: error.errorDescription ?? "Couldn't refresh.", kind: .refresh, retry: .refresh)
        }
        lastError = storeError
        if shows.isEmpty && phase != .loaded { phase = .failedInitial(error) }
        Log.store.error("Refresh (\(String(describing: reason), privacy: .public)) failed: \(String(describing: error), privacy: .public)")
        emit(.refreshFailed(storeError))
    }

    // MARK: - Polling

    func startPollingIfNeeded() {
        guard !activeScenes.isEmpty, !isPolling, let interval = settings.refreshInterval else { return }
        let clock = self.clock
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await clock.sleep(for: interval) } catch { return }
                guard let self, !Task.isCancelled else { return }
                if isOnline { await refresh(.timer) }
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func restartPollingIfNeeded() {
        stopPolling()
        startPollingIfNeeded()
    }

    // MARK: - Connectivity

    func observeNetwork() {
        withObservationTracking {
            _ = network.isOnline
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                observeNetwork()                 // re-arm before the (possibly long) reconnect work so no edge is lost
                await networkDidChange()
            }
        }
    }

    /// Compares the monitor's current value with the last one we acted on, so coalesced/late callbacks are harmless.
    func networkDidChange() async {
        let online = network.isOnline
        guard online != lastKnownOnline else { return }
        lastKnownOnline = online
        if online {
            if lastError?.kind == .offline { lastError = nil }
            emit(.cameOnline)
            await flushOfflineQueue()
            await refresh(.reconnected)
        } else {
            lastError = StoreError(message: "You're offline.", kind: .offline, retry: .refresh)
            emit(.wentOffline)
        }
    }
}
