import type { Metadata, Viewport } from "next";
import { Inter, Inter_Tight } from "next/font/google";
import Script from "next/script";
import { DesktopVersionProvider } from "@/components/DesktopVersion";
import "./globals.css";
import { DESCRIPTION as description, SITE_URL, TITLE as title } from "@/lib/site";

const interTight = Inter_Tight({ subsets: ["latin"], variable: "--font-inter-tight", display: "swap" });
const inter = Inter({ subsets: ["latin"], variable: "--font-inter", display: "swap" });

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title,
  description,
  applicationName: "Committed",
  alternates: { canonical: "/" },
  openGraph: { type: "website", url: "/", siteName: "Committed", title, description },
  twitter: { card: "summary_large_image", title, description },
};

export const viewport: Viewport = { themeColor: "#050505", colorScheme: "dark" };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={`${interTight.variable} ${inter.variable}`}>
      <body>
        <DesktopVersionProvider>{children}</DesktopVersionProvider>
        <Script
          src="https://static.cloudflareinsights.com/beacon.min.js"
          data-cf-beacon='{"token":"8d8809e377f74a04a7defb12df6ce9e9"}'
          strategy="afterInteractive"
        />
      </body>
    </html>
  );
}
