import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "Watch Tonight",
  description: "Watch Tonight lives in its apps",
  robots: { index: false },
};

const body = {
  margin: 0, minHeight: "100vh", display: "grid", placeItems: "center", textAlign: "center",
  background: "#141214", color: "#F3ECE0", font: "17px/1.5 system-ui, sans-serif",
} as const;

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body style={body}>{children}</body>
    </html>
  );
}
