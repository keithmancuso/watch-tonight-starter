// All times are milliseconds on the TV. Visibility alone never authorizes a launch.
module.exports = function policy() {
  let enabled = false, mode = null, phase = 'idle', since = 0, revision = 0;
  // A live update can arrive before the panel finishes switching to Art.
  // Remember it after one second, but keep the full Art cancellation window.
  const sampleAfter = 1000, settle = 1500;
  let watched = null, firstMiss = null, permit = 0;
  function enter(next, time) {
    phase = next;
    since = time;
    revision++;
    watched = null;
    firstMiss = null;
    permit = 0;
  }
  function signal(action, time) {
    if (action === 'off') {
      enabled = false;
      enter('idle', time);
    } else if (action === 'shown') {
      enabled = true;
      enter('shown', time);
    } else if (!enabled) return;
    else if (action === 'aside') enter('idle', time);
    else if (action === 'app') enter('opening', time);
    // Goodnight asked for Art Mode: wait for the panel to leave art before bringing the app back.
    else if (action === 'art') enter('art', time);
    else if (phase === 'shown' && action === 'covered') enter('pending', time);
  }
  function panel(value, time) {
    const previous = mode;
    mode = value;
    if (!enabled || phase === 'idle') return;
    if (mode === '3') enter('art', time);
    else if (mode !== '5') {
      // A reconnect cannot revive an earlier launch decision.
      permit = 0;
      firstMiss = null;
      revision++;
    } else if (phase === 'art' && previous === '3') {
      enter('pending', time);
      permit = time;
    } else if (phase === 'pending' && time - since >= sampleAfter) permit = time;
    else if (phase === 'watching' && firstMiss !== null && time - firstMiss >= sampleAfter)
      permit = time;
  }
  function delay(time, lastStart) {
    if (phase === 'opening') return 1600;
    if (phase === 'pending' && permit && time - permit < 4000) {
      const due = Math.max(since + settle, permit);
      // Wake immediately for new evidence, but don't spin on incomplete scans.
      if (lastStart < due) return Math.max(0, Math.min(800, due - time));
    }
    return 800;
  }
  function scan(time) {
    if (phase === 'pending' && time - since > 25000) enter('idle', time);
    if (phase === 'opening' && time - since > 45000) enter('idle', time);
    if (phase === 'watching') return { revision, watched };
    if (phase === 'opening' || (phase === 'pending' && time - since >= 800))
      return { revision, watched: null };
    return null;
  }
  function observe(probe, visible, time) {
    if (probe.revision !== revision) return false;
    if (visible === undefined) {
      if (phase === 'watching') { firstMiss = null; permit = 0; }
      return false;
    }
    if (visible) {
      if (phase !== 'watching' || visible !== watched) {
        enter('watching', time);
        watched = visible;
      }
      firstMiss = null;
      permit = 0;
    } else if (phase === 'watching') {
      // Count the first confirmed absence toward the settling interval.
      if (firstMiss === null) firstMiss = time;
      else {
        const duringExit = permit;
        enter('pending', firstMiss);
        permit = duringExit;
      }
    } else if (phase === 'pending' && mode === '5' && permit && time >= permit &&
               time - permit < 4000 && time - since >= settle && time - since <= 25000 &&
               probe.started >= permit) {
      enter('idle', time); // One attempt per event, even if launch fails.
      return true;
    }
    return false;
  }
  return {signal, panel, delay, scan, observe, status: () => ({phase, mode, enabled})};
};
