/**
 * "Clawd on a CRT" — the Watch Tonight icon, drawn on a 1024 × 1024 canvas.
 * Mirrors apple/Scripts/make_icons.py (same colours and geometry) so the web favicon,
 * the apple-touch icon and the native app icons match.
 */
export const ICON_FIELD = "linear-gradient(180deg, #E08262 0%, #C96648 100%)";
const SET = "#1B181A";
const SCREEN = "#F3ECE0";
const CLAWD = "#D97757";

export function IconArt({ size }: { size: number }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 1024 1024">
      {/* antennas */}
      <line x1="512" y1="297" x2="348" y2="123" stroke={SET} strokeWidth="29" />
      <line x1="512" y1="297" x2="676" y2="123" stroke={SET} strokeWidth="29" />
      <circle cx="348" cy="123" r="26" fill={SET} />
      <circle cx="676" cy="123" r="26" fill={SET} />
      <circle cx="512" cy="297" r="14" fill={SET} />
      {/* feet */}
      <rect x="251" y="846" width="72" height="55" fill={SET} />
      <rect x="701" y="846" width="72" height="55" fill={SET} />
      {/* set + screen */}
      <rect x="113" y="297" width="799" height="553" rx="72" fill={SET} />
      <rect x="159" y="343" width="589" height="461" rx="46" fill={SCREEN} />
      {/* knobs + slats */}
      <circle cx="829" cy="415" r="33" fill={SCREEN} />
      <circle cx="829" cy="517" r="33" fill={SCREEN} />
      <rect x="794" y="609" width="72" height="12" fill={SCREEN} />
      <rect x="794" y="645" width="72" height="12" fill={SCREEN} />
      <rect x="794" y="681" width="72" height="12" fill={SCREEN} />
      <rect x="794" y="717" width="72" height="12" fill={SCREEN} />
      {/* Clawd */}
      <rect x="331" y="456" width="244" height="193" fill={CLAWD} />
      <rect x="271" y="517" width="61" height="71" fill={CLAWD} />
      <rect x="575" y="517" width="61" height="71" fill={CLAWD} />
      <rect x="331" y="649" width="37" height="61" fill={CLAWD} />
      <rect x="402" y="649" width="37" height="61" fill={CLAWD} />
      <rect x="467" y="649" width="37" height="61" fill={CLAWD} />
      <rect x="538" y="649" width="37" height="61" fill={CLAWD} />
      <rect x="362" y="486" width="30" height="30" fill={SET} />
      <rect x="514" y="486" width="30" height="30" fill={SET} />
    </svg>
  );
}
