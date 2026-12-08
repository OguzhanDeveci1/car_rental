"use client"

import { Toaster as Sonner, type ToasterProps } from "sonner"
import { CircleCheckIcon, InfoIcon, TriangleAlertIcon, OctagonXIcon, Loader2Icon } from "lucide-react"

// Tek açık tema kullanıldığı için next-themes kaldırıldı; renkler tema
// tokenlarından gelir. Bildirimler sonner'ın aria-live bölgesinde okunur.
const Toaster = ({ ...props }: ToasterProps) => {
  return (
    <Sonner
      theme="light"
      className="toaster group"
      icons={{
        success: <CircleCheckIcon className="size-4 text-basari-metin" aria-hidden="true" />,
        info: <InfoIcon className="size-4 text-bilgi-metin" aria-hidden="true" />,
        warning: <TriangleAlertIcon className="size-4 text-uyari-metin" aria-hidden="true" />,
        error: <OctagonXIcon className="size-4 text-hata" aria-hidden="true" />,
        loading: <Loader2Icon className="size-4 animate-spin" aria-hidden="true" />,
      }}
      style={
        {
          "--normal-bg": "var(--popover)",
          "--normal-text": "var(--popover-foreground)",
          "--normal-border": "var(--border)",
          "--border-radius": "calc(var(--radius) * 1.4)",
        } as React.CSSProperties
      }
      toastOptions={{
        classNames: {
          toast: "cn-toast shadow-sicak-lg font-sans",
          description: "!text-muted-foreground",
        },
      }}
      {...props}
    />
  )
}

export { Toaster }
