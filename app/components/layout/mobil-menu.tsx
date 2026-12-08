"use client";

import { useState } from "react";
import { Menu } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from "@/components/ui/sheet";
import type { UygulamaRolu } from "@/lib/auth/kullanicilar";
import { KenarMenu } from "./kenar-menu";
import { Marka } from "./marka";

/** Tablet ve telefonda kenar çubuğunun yerini alan çekmece. */
export function MobilMenu({ rol }: { rol: UygulamaRolu }) {
  const [acik, setAcik] = useState(false);
  return (
    <Sheet open={acik} onOpenChange={setAcik}>
      <SheetTrigger asChild>
        <Button variant="outline" size="icon" className="lg:hidden" aria-label="Menüyü aç">
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent side="left" className="w-72 border-none bg-sidebar p-5 text-sidebar-foreground [&>button]:text-sidebar-foreground">
        <SheetHeader className="p-0">
          <SheetTitle className="sr-only">Ana menü</SheetTitle>
          <SheetDescription className="sr-only">Sayfalar arasında gezinin.</SheetDescription>
          <Marka />
        </SheetHeader>
        <div className="mt-6 overflow-y-auto overscroll-contain">
          <KenarMenu rol={rol} tiklaninca={() => setAcik(false)} />
        </div>
      </SheetContent>
    </Sheet>
  );
}
