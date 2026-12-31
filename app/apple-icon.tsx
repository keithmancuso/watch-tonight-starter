import { ImageResponse } from "next/og";
import { IconArt, ICON_FIELD } from "@/lib/icon-art";

export const size = { width: 180, height: 180 };
export const contentType = "image/png";

// Full-bleed: iOS applies its own corner mask to the apple-touch icon.
export default function AppleIcon() {
  return new ImageResponse(
    (
      <div
        style={{
          width: 180,
          height: 180,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          backgroundImage: ICON_FIELD,
        }}
      >
        <IconArt size={180} />
      </div>
    ),
    { ...size }
  );
}
