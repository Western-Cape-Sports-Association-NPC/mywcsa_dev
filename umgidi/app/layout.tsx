import type { Metadata } from "next";
import "./site.css";
export const metadata: Metadata = { title: "The Residence - Khanyiso Ngalo", description: "The Residence - Khanyiso Ngalo. A family celebration on 19 December 2026 in Dordrecht, Eastern Cape.", robots: { index: true, follow: true }, metadataBase: new URL("https://umgidi-wakwa-ngalo.vercel.app") };
export default function RootLayout({children}:{children:React.ReactNode}) { return <html lang="en"><body>{children}</body></html>; }
