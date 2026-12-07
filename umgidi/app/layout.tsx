import type { Metadata } from "next";
import "./site.css";
export const metadata: Metadata = { title: "UMGIDI WAKWA NGALO | Khanyiso Ngalo", description: "A family celebration honouring Khanyiso Ngalo. 19 December 2026 · Dordrecht, Eastern Cape.", robots: { index: true, follow: true }, metadataBase: new URL("https://umgidi-wakwa-ngalo.vercel.app") };
export default function RootLayout({children}:{children:React.ReactNode}) { return <html lang="en"><body>{children}</body></html>; }
