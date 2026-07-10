// correspondence-chain-modal.tsx — Simple graphical timeline modal for correspondence chains
// Shows a vertical timeline with just person name and date - mobile friendly
"use client";
import { useMemo } from "react";
import { UserAvatar } from "./user-avatar";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@/components/ui/dialog";
import {
  ArrowDownLeft,
  ArrowUpRight,
  X,
  MapPin,
} from "lucide-react";
import { getCorrespondenceChain } from "@/lib/correspondence-chain";
import { toPersianDigits } from "@/lib/jalali-utils";
import { cn } from "@/lib/utils";
import type { Correspondence } from "@/lib/types";

interface CorrespondenceChainModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  correspondences: Correspondence[];
  currentId: string;
  onSelect: (id: string) => void;
}

export function CorrespondenceChainModal({
  open,
  onOpenChange,
  correspondences,
  currentId,
  onSelect,
}: CorrespondenceChainModalProps) {
  const chain = useMemo(
    () => getCorrespondenceChain(correspondences, currentId),
    [correspondences, currentId]
  );

  const handleSelect = (id: string) => {
    onSelect(id);
    onOpenChange(false);
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-md max-h-[85vh] overflow-hidden flex flex-col" dir="rtl">
        <DialogHeader>
          <DialogTitle className="text-right flex items-center justify-between">
            <span>زنجیره مکاتبات</span>
            <span className="text-xs text-muted-foreground font-normal">
              {toPersianDigits(chain.length)} نامه
            </span>
          </DialogTitle>
          <DialogDescription className="text-right">
            برای مشاهده هر مکاتبه، روی آن کلیک کنید
          </DialogDescription>
        </DialogHeader>

        {/* Vertical timeline - mobile friendly */}
        <div className="flex-1 overflow-y-auto px-2 py-2">
          {chain.length <= 1 ? (
            <div className="py-8 text-center text-muted-foreground">
              <p className="text-sm">این مکاتبه بخشی از زنجیره‌ای نیست.</p>
            </div>
          ) : (
            <ol className="relative">
              {/* Vertical line */}
              <div className="absolute right-[19px] top-4 bottom-4 w-0.5 bg-border" />

              {chain.map((letter, idx) => {
                const isCurrent = letter.id === currentId;
                const isInbound = letter.direction === "inbound";
                const personName = isInbound
                  ? letter.senderName || letter.from
                  : letter.receiverName || letter.to;
                const otherParty = isInbound ? letter.from : letter.to;

                return (
                  <li key={letter.id} className="relative pb-4 last:pb-0">
                    <button
                      onClick={() => handleSelect(letter.id)}
                      className={cn(
                        "w-full text-right flex items-start gap-3 p-2 rounded-lg transition-colors",
                        isCurrent
                          ? "bg-primary/5 ring-1 ring-primary/20"
                          : "hover:bg-accent/40"
                      )}
                    >
                      {/* Timeline dot */}
                      <div className="relative shrink-0 mt-1">
                        <div className={cn(
                          "size-10 rounded-full flex items-center justify-center border-2",
                          isCurrent
                            ? "border-primary bg-primary text-primary-foreground"
                            : isInbound
                            ? "border-success/40 bg-success/10 text-success"
                            : "border-info/40 bg-info/10 text-info"
                        )}>
                          {isInbound ? (
                            <ArrowDownLeft className="size-4" />
                          ) : (
                            <ArrowUpRight className="size-4" />
                          )}
                        </div>
                        {isCurrent && (
                          <div className="absolute -top-1 -right-1 size-3 rounded-full bg-primary ring-2 ring-background" />
                        )}
                      </div>

                      {/* Content - just name and date */}
                      <div className="flex-1 min-w-0 pt-1">
                        <div className="flex items-center justify-between gap-2 mb-0.5">
                          <p className={cn(
                            "text-sm font-semibold truncate",
                            isCurrent ? "text-primary" : "text-foreground"
                          )}>
                            {personName}
                          </p>
                          <span className="text-[11px] text-muted-foreground font-mono shrink-0">
                            {toPersianDigits(letter.date)}
                          </span>
                        </div>
                        <p className="text-[11px] text-muted-foreground truncate">
                          {otherParty}
                        </p>
                        {isCurrent && (
                          <span className="inline-block mt-1 text-[9px] px-1.5 py-0.5 rounded-full bg-primary text-primary-foreground font-bold">
                            مکاتبه فعلی
                          </span>
                        )}
                      </div>
                    </button>
                  </li>
                );
              })}
            </ol>
          )}
        </div>

        {/* Footer */}
        <div className="border-t p-3 flex items-center justify-between text-[11px] text-muted-foreground">
          <span>
            {toPersianDigits(chain.filter((c) => c.direction === "outbound").length)} صادره
            {" • "}
            {toPersianDigits(chain.filter((c) => c.direction === "inbound").length)} وارده
          </span>
          <Button variant="ghost" size="sm" onClick={() => onOpenChange(false)}>
            بستن
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
