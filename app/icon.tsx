import { ImageResponse } from "next/og";
import { IconArt, ICON_FIELD } from "@/lib/icon-art";

export const size = { width: 32, height: 32 };
export const contentType = "image/png";

export default function Icon() {
  return new ImageResponse(
    (
      <div
        style={{
          width: 32,
          height: 32,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          backgroundImage: ICON_FIELD,
          borderRadius: 6,
        }}
      >
        <IconArt size={32} />
      </div>
    ),
    { ...size }
  );
}
