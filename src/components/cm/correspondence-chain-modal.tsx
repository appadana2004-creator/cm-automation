// correspondence-chain-modal.tsx — Graphical horizontal timeline for correspondence chains
// Design based on reference image: alternating top/bottom cards, central timeline axis
"use client";
import { useMemo } from "react";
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
  Calendar,
  User as UserIcon,
  Building2,
  ChevronLeft,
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

// Color schemes for inbound (green) and outbound (blue)
const COLOR_SCHEMES = {
  inbound: {
    bg: "bg-emerald-50",
    border: "border-emerald-200",
    dot: "bg-emerald-500",
    badge: "bg-emerald-500",
    icon: "text-emerald-600",
    label: "text-emerald-700",
    connector: "border-emerald-400",
    label_text: "وارده",
  },
  outbound: {
    bg: "bg-sky-50",
    border: "border-sky-200",
    dot: "bg-sky-500",
    badge: "bg-sky-500",
    icon: "text-sky-600",
    label: "text-sky-700",
    connector: "border-sky-400",
    label_text: "صادره",
  },
};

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
      <DialogContent className="max-w-5xl max-h-[90vh] overflow-hidden flex flex-col" dir="rtl">
        <DialogHeader>
          <DialogTitle className="text-right flex items-center justify-between">
            <span>زنجیره مکاتبات</span>
            <span className="text-xs text-muted-foreground font-normal">
              {toPersianDigits(chain.length)} نامه
            </span>
          </DialogTitle>
          <DialogDescription className="text-right">
            برای مشاهده هر مکاتبه، روی کارت آن کلیک کنید
          </DialogDescription>
        </DialogHeader>

        {/* Horizontal timeline */}
        <div className="flex-1 overflow-x-auto overflow-y-auto p-4">
          {chain.length <= 1 ? (
            <div className="py-12 text-center text-muted-foreground">
              <p className="text-sm">این مکاتبه بخشی از زنجیره‌ای نیست.</p>
            </div>
          ) : (
            <div className="relative inline-block min-w-full">
              {/* Timeline grid: 3 rows - top cards, center axis, bottom cards */}
              <div className="grid grid-rows-[auto_40px_auto] gap-0">
                {/* Top row cards */}
                <div className="flex">
                  {chain.map((letter, idx) => {
                    const isInbound = letter.direction === "inbound";
                    const colors = isInbound ? COLOR_SCHEMES.inbound : COLOR_SCHEMES.outbound;
                    const isTop = idx % 2 === 0; // Even indices on top
                    const isCurrent = letter.id === currentId;
                    const personName = isInbound
                      ? letter.senderName || letter.from
                      : letter.receiverName || letter.to;
                    const personRole = isInbound ? letter.senderRole : letter.receiverRole;

                    if (!isTop) {
                      // Empty spacer for bottom-row items
                      return <div key={letter.id} className="w-[200px] shrink-0" />;
                    }

                    return (
                      <div key={letter.id} className="w-[200px] shrink-0 flex flex-col items-center">
                        {/* Card */}
                        <button
                          onClick={() => handleSelect(letter.id)}
                          className={cn(
                            "w-[190px] rounded-lg border p-3 text-right transition-all hover:shadow-md",
                            colors.bg,
                            colors.border,
                            isCurrent && "ring-2 ring-primary ring-offset-2"
                          )}
                        >
                          {/* Number badge + direction label */}
                          <div className="flex items-center justify-between mb-2">
                            <span className={cn(
                              "size-6 rounded-full flex items-center justify-center text-[11px] font-bold text-white",
                              colors.badge
                            )}>
                              {toPersianDigits(idx + 1)}
                            </span>
                            <span className={cn(
                              "text-[10px] font-medium flex items-center gap-1",
                              colors.label
                            )}>
                              {isInbound ? <ArrowDownLeft className="size-3" /> : <ArrowUpRight className="size-3" />}
                              {colors.label_text}
                            </span>
                          </div>

                          {/* Person + role */}
                          <div className="flex items-center gap-1.5 mb-1.5">
                            <UserIcon className={cn("size-3.5 shrink-0", colors.icon)} />
                            <div className="min-w-0">
                              <p className="text-xs font-semibold text-foreground truncate">
                                {personName}
                              </p>
                              {personRole && (
                                <p className={cn("text-[10px] truncate", colors.label)}>
                                  {personRole}
                                </p>
                              )}
                            </div>
                          </div>

                          {/* Subject */}
                          <p className="text-[11px] text-foreground/80 leading-snug line-clamp-2 mb-2 min-h-[28px]">
                            {letter.subject}
                          </p>

                          {/* Date */}
                          <div className="flex items-center gap-1 text-[10px] text-muted-foreground">
                            <Calendar className={cn("size-3", colors.icon)} />
                            <span>{toPersianDigits(letter.date)}</span>
                          </div>

                          {isCurrent && (
                            <div className="mt-2 text-[9px] font-bold text-center py-0.5 rounded bg-primary text-primary-foreground">
                              مکاتبه فعلی
                            </div>
                          )}
                        </button>

                        {/* Dashed connector down to timeline */}
                        <div className={cn("w-px h-6 border-l-2 border-dashed my-1", colors.connector)} />
                      </div>
                    );
                  })}
                </div>

                {/* Center timeline axis with dots */}
                <div className="relative flex items-center">
                  {/* Horizontal line */}
                  <div className="absolute inset-x-0 top-1/2 h-0.5 bg-foreground/30" />
                  {/* Arrow at end (left side in RTL) */}
                  <div className="absolute left-0 top-1/2 -translate-y-1/2 -ml-1">
                    <ChevronLeft className="size-4 text-foreground/40" />
                  </div>

                  {chain.map((letter, idx) => {
                    const isInbound = letter.direction === "inbound";
                    const colors = isInbound ? COLOR_SCHEMES.inbound : COLOR_SCHEMES.outbound;
                    const isCurrent = letter.id === currentId;

                    return (
                      <div key={letter.id} className="w-[200px] shrink-0 flex justify-center">
                        <div className={cn(
                          "size-4 rounded-full border-2 border-background z-10",
                          colors.dot,
                          isCurrent && "ring-2 ring-primary ring-offset-1 size-5"
                        )} />
                      </div>
                    );
                  })}
                </div>

                {/* Bottom row cards */}
                <div className="flex">
                  {chain.map((letter, idx) => {
                    const isInbound = letter.direction === "inbound";
                    const colors = isInbound ? COLOR_SCHEMES.inbound : COLOR_SCHEMES.outbound;
                    const isTop = idx % 2 === 0;
                    const isCurrent = letter.id === currentId;
                    const personName = isInbound
                      ? letter.senderName || letter.from
                      : letter.receiverName || letter.to;
                    const personRole = isInbound ? letter.senderRole : letter.receiverRole;

                    if (isTop) {
                      // Empty spacer for top-row items
                      return <div key={letter.id} className="w-[200px] shrink-0" />;
                    }

                    return (
                      <div key={letter.id} className="w-[200px] shrink-0 flex flex-col items-center">
                        {/* Dashed connector up to timeline */}
                        <div className={cn("w-px h-6 border-l-2 border-dashed my-1", colors.connector)} />

                        {/* Card */}
                        <button
                          onClick={() => handleSelect(letter.id)}
                          className={cn(
                            "w-[190px] rounded-lg border p-3 text-right transition-all hover:shadow-md",
                            colors.bg,
                            colors.border,
                            isCurrent && "ring-2 ring-primary ring-offset-2"
                          )}
                        >
                          {/* Number badge + direction label */}
                          <div className="flex items-center justify-between mb-2">
                            <span className={cn(
                              "size-6 rounded-full flex items-center justify-center text-[11px] font-bold text-white",
                              colors.badge
                            )}>
                              {toPersianDigits(idx + 1)}
                            </span>
                            <span className={cn(
                              "text-[10px] font-medium flex items-center gap-1",
                              colors.label
                            )}>
                              {isInbound ? <ArrowDownLeft className="size-3" /> : <ArrowUpRight className="size-3" />}
                              {colors.label_text}
                            </span>
                          </div>

                          {/* Person + role */}
                          <div className="flex items-center gap-1.5 mb-1.5">
                            <UserIcon className={cn("size-3.5 shrink-0", colors.icon)} />
                            <div className="min-w-0">
                              <p className="text-xs font-semibold text-foreground truncate">
                                {personName}
                              </p>
                              {personRole && (
                                <p className={cn("text-[10px] truncate", colors.label)}>
                                  {personRole}
                                </p>
                              )}
                            </div>
                          </div>

                          {/* Subject */}
                          <p className="text-[11px] text-foreground/80 leading-snug line-clamp-2 mb-2 min-h-[28px]">
                            {letter.subject}
                          </p>

                          {/* Date */}
                          <div className="flex items-center gap-1 text-[10px] text-muted-foreground">
                            <Calendar className={cn("size-3", colors.icon)} />
                            <span>{toPersianDigits(letter.date)}</span>
                          </div>

                          {isCurrent && (
                            <div className="mt-2 text-[9px] font-bold text-center py-0.5 rounded bg-primary text-primary-foreground">
                              مکاتبه فعلی
                            </div>
                          )}
                        </button>
                      </div>
                    );
                  })}
                </div>
              </div>
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="border-t p-3 flex items-center justify-between text-[11px] text-muted-foreground">
          <div className="flex items-center gap-3">
            <span className="flex items-center gap-1">
              <span className="size-2.5 rounded-full bg-sky-500" />
              صادره: {toPersianDigits(chain.filter((c) => c.direction === "outbound").length)}
            </span>
            <span className="flex items-center gap-1">
              <span className="size-2.5 rounded-full bg-emerald-500" />
              وارده: {toPersianDigits(chain.filter((c) => c.direction === "inbound").length)}
            </span>
          </div>
          <Button variant="ghost" size="sm" onClick={() => onOpenChange(false)}>
            بستن
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
