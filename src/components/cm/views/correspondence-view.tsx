// correspondence-view.tsx — Correspondence management with timeline
"use client";
import { useState, useMemo } from "react";
import { useNav } from "@/lib/nav-context";
import { PageHeader } from "../page-header";
import { StatusBadge } from "../status-badge";
import { EntityFormModal, type FormField } from "../entity-form-modal";
import { CorrespondenceTimeline } from "../correspondence-timeline";
import { UserAvatar } from "../user-avatar";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import {
  Mail,
  Plus,
  Search,
  Inbox,
  Send,
  ArrowDownLeft,
  ArrowUpRight,
  Paperclip,
  Clock,
  Calendar,
  Building,
  Reply,
  Forward,
  Eye,
  User as UserIcon,
} from "lucide-react";
import { correspondences } from "@/lib/mock-data";
import { faNum, faLabels } from "@/lib/fa-utils";
import { toPersianDigits } from "@/lib/jalali-utils";
import { cn } from "@/lib/utils";
import type { Correspondence } from "@/lib/types";

export function CorrespondenceView() {
  const { navigate } = useNav();
  const [tab, setTab] = useState<"all" | "inbound" | "outbound">("all");
  const [search, setSearch] = useState("");
  const [selected, setSelected] = useState<Correspondence | null>(null);
  const [modalOpen, setModalOpen] = useState(false);

  const letterFormFields: FormField[] = [
    { name: "subject", label: "موضوع نامه", type: "text", placeholder: "مثال: درخواست تأیید نقشه‌ها", required: true, colSpan: 2 },
    {
      name: "direction",
      label: "نوع نامه",
      type: "select",
      required: true,
      defaultValue: "outbound",
      options: [
        { value: "outbound", label: "صادره (ارسالی)" },
        { value: "inbound", label: "وارده (دریافتی)" },
      ],
    },
    {
      name: "project",
      label: "پروژه مربوطه",
      type: "select",
      options: [
        { value: "p-1001", label: "برج مسکونی آرین" },
        { value: "p-1002", label: "مجتمع تجاری-اداری پاسارگاد" },
        { value: "p-1003", label: "بیمارستان تخصصی شفا" },
        { value: "none", label: "بدون پروژه" },
      ],
    },
    { name: "from", label: "فرستنده", type: "text", placeholder: "نام فرستنده", required: true },
    { name: "to", label: "گیرنده", type: "text", placeholder: "نام گیرنده", required: true },
    { name: "date", label: "تاریخ", type: "date", placeholder: "1403/10/01", required: true },
    {
      name: "priority",
      label: "اولویت",
      type: "select",
      defaultValue: "medium",
      options: [
        { value: "low", label: "کم" },
        { value: "medium", label: "متوسط" },
        { value: "high", label: "بالا" },
        { value: "critical", label: "بحرانی" },
      ],
    },
    { name: "body", label: "متن نامه", type: "textarea", placeholder: "متن کامل نامه...", colSpan: 2 },
  ];

  const filtered = useMemo(() => {
    return correspondences.filter((c) => {
      const matchTab = tab === "all" || c.direction === tab;
      const matchSearch =
        !search ||
        c.subject.includes(search) ||
        c.number.includes(search) ||
        c.from.includes(search) ||
        c.to.includes(search);
      return matchTab && matchSearch;
    });
  }, [tab, search]);

  return (
    <div className="space-y-6">
      <PageHeader
        title="مکاتبات"
        subtitle={`${faNum(correspondences.length)} نامه • مدیریت مکاتبات وارده و صادره`}
        icon={Mail}
        actions={
          <Button size="sm" onClick={() => setModalOpen(true)}>
            <Plus className="size-4" />
            نامه جدید
          </Button>
        }
      />

      <EntityFormModal
        open={modalOpen}
        onOpenChange={setModalOpen}
        title="ایجاد نامه جدید"
        description="فرم زیر را برای ثبت نامه جدید تکمیل کنید"
        icon={<Mail className="size-5 text-primary" />}
        fields={letterFormFields}
        submitLabel="ثبت نامه"
        size="lg"
        onSubmit={async (data) => {
          console.log("New letter:", data);
        }}
      />

      {/* Stats */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        {[
          { label: "وارده", value: faNum(correspondences.filter(c => c.direction === "inbound").length), icon: Inbox, color: "text-success" },
          { label: "صادره", value: faNum(correspondences.filter(c => c.direction === "outbound").length), icon: Send, color: "text-info" },
          { label: "پاسخ داده شده", value: faNum(correspondences.filter(c => c.status === "answered").length), icon: Reply, color: "text-primary" },
          { label: "در انتظار", value: faNum(correspondences.filter(c => c.status === "in_review" || c.status === "sent").length), icon: Clock, color: "text-warning-foreground" },
        ].map((stat) => (
          <Card key={stat.label}>
            <CardContent className="p-4">
              <div className="flex items-center justify-between">
                <div>
                  <p className="text-xs text-muted-foreground">{stat.label}</p>
                  <p className="text-xl font-bold mt-1">{stat.value}</p>
                </div>
                <stat.icon className={cn("size-5", stat.color)} />
              </div>
            </CardContent>
          </Card>
        ))}
      </div>

      {/* Tabs + Search */}
      <Card>
        <CardContent className="p-4">
          <div className="flex flex-col sm:flex-row gap-3">
            <Tabs value={tab} onValueChange={(v) => setTab(v as typeof tab)}>
              <TabsList className="grid grid-cols-3 w-full sm:w-auto">
                <TabsTrigger value="all" className="gap-1.5">
                  <Mail className="size-3.5" />
                  همه
                </TabsTrigger>
                <TabsTrigger value="inbound" className="gap-1.5">
                  <Inbox className="size-3.5" />
                  وارده
                </TabsTrigger>
                <TabsTrigger value="outbound" className="gap-1.5">
                  <Send className="size-3.5" />
                  صادره
                </TabsTrigger>
              </TabsList>
            </Tabs>
            <div className="relative flex-1">
              <Search className="absolute right-3 top-1/2 -translate-y-1/2 size-4 text-muted-foreground pointer-events-none" />
              <Input
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder="جستجو در موضوع، شماره یا طرف..."
                className="pr-9"
              />
            </div>
          </div>
        </CardContent>
      </Card>

      {/* Correspondence list */}
      <Card className="overflow-hidden">
        <CardContent className="p-0">
          <ul className="divide-y">
            {filtered.map((c) => (
              <li key={c.id}>
                <button
                  onClick={() => setSelected(c)}
                  className="w-full text-right p-4 hover:bg-accent/30 transition-colors flex items-start gap-3"
                >
                  <div className={cn(
                    "size-10 rounded-lg flex items-center justify-center shrink-0",
                    c.direction === "inbound" ? "bg-success/10 text-success" : "bg-info/10 text-info"
                  )}>
                    {c.direction === "inbound" ? <ArrowDownLeft className="size-5" /> : <ArrowUpRight className="size-5" />}
                  </div>
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center justify-between gap-2 mb-1">
                      <p className="text-sm font-semibold truncate">{c.subject}</p>
                      <span className="text-[11px] text-muted-foreground shrink-0">{c.date}</span>
                    </div>
                    <div className="flex items-center gap-2 text-[11px] text-muted-foreground mb-2">
                      <span className="font-mono">{c.number}</span>
                      <span>•</span>
                      <span>{c.from} ← {c.to}</span>
                      {c.attachments > 0 && (
                        <>
                          <span>•</span>
                          <span className="flex items-center gap-0.5">
                            <Paperclip className="size-3" />
                            {faNum(c.attachments)}
                          </span>
                        </>
                      )}
                    </div>
                    <div className="flex items-center gap-2">
                      <StatusBadge status={c.direction} />
                      <StatusBadge status={c.status} />
                      <StatusBadge status={c.priority} />
                      {c.projectName && (
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            navigate("project-details", c.projectId);
                          }}
                          className="text-[11px] text-primary hover:underline truncate"
                        >
                          {c.projectName}
                        </button>
                      )}
                    </div>
                  </div>
                </button>
              </li>
            ))}
            {filtered.length === 0 && (
              <li className="text-center py-12 text-muted-foreground text-sm">
                <Mail className="size-10 mx-auto mb-2 opacity-30" />
                مکاتبه‌ای یافت نشد.
              </li>
            )}
          </ul>
        </CardContent>
      </Card>

      {/* Detail dialog */}
      {selected && (
        <div
          className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4"
          onClick={() => setSelected(null)}
        >
          <Card
            className="w-full max-w-4xl max-h-[90vh] overflow-hidden flex flex-col"
            onClick={(e) => e.stopPropagation()}
          >
            <CardContent className="flex flex-col h-full p-0">
              {/* Header */}
              <div className="flex items-start justify-between gap-3 p-5 border-b">
                <div className="flex items-start gap-3 min-w-0 flex-1">
                  <div className={cn(
                    "size-10 rounded-lg flex items-center justify-center shrink-0",
                    selected.direction === "inbound" ? "bg-success/10 text-success" : "bg-info/10 text-info"
                  )}>
                    {selected.direction === "inbound" ? <ArrowDownLeft className="size-5" /> : <ArrowUpRight className="size-5" />}
                  </div>
                  <div className="min-w-0">
                    <h3 className="font-semibold text-sm">{selected.subject}</h3>
                    <div className="flex items-center gap-2 mt-0.5">
                      <p className="text-[11px] text-muted-foreground font-mono">{selected.number}</p>
                      {selected.action && (
                        <span className="text-[10px] px-1.5 py-0.5 rounded bg-muted text-muted-foreground">
                          {selected.action}
                        </span>
                      )}
                    </div>
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <StatusBadge status={selected.direction} />
                  <StatusBadge status={selected.status} />
                  <Button variant="ghost" size="icon" onClick={() => setSelected(null)} className="size-7 shrink-0">
                    ✕
                  </Button>
                </div>
              </div>

              {/* Timeline (chain navigation) */}
              <div className="p-5 border-b bg-muted/20">
                <CorrespondenceTimeline
                  correspondences={correspondences}
                  currentId={selected.id}
                  onSelect={(id) => {
                    const next = correspondences.find((c) => c.id === id);
                    if (next) setSelected(next);
                  }}
                />
              </div>

              {/* Metadata with sender/receiver person info */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 p-5 border-b">
                {/* Sender */}
                <div className="space-y-2">
                  <p className="text-xs text-muted-foreground flex items-center gap-1">
                    <ArrowUpRight className="size-3" />
                    فرستنده
                  </p>
                  <div className="flex items-center gap-2">
                    <UserAvatar name={selected.senderName || selected.from} size="sm" />
                    <div className="min-w-0">
                      <p className="font-medium text-sm truncate">
                        {selected.senderName || selected.from}
                      </p>
                      {selected.senderRole && (
                        <p className="text-[11px] text-primary">{selected.senderRole}</p>
                      )}
                    </div>
                  </div>
                  <p className="text-[11px] text-muted-foreground flex items-center gap-1">
                    <Building className="size-3" />
                    {selected.from}
                  </p>
                </div>

                {/* Receiver */}
                <div className="space-y-2">
                  <p className="text-xs text-muted-foreground flex items-center gap-1">
                    <ArrowDownLeft className="size-3" />
                    گیرنده
                  </p>
                  <div className="flex items-center gap-2">
                    <UserAvatar name={selected.receiverName || selected.to} size="sm" />
                    <div className="min-w-0">
                      <p className="font-medium text-sm truncate">
                        {selected.receiverName || selected.to}
                      </p>
                      {selected.receiverRole && (
                        <p className="text-[11px] text-primary">{selected.receiverRole}</p>
                      )}
                    </div>
                  </div>
                  <p className="text-[11px] text-muted-foreground flex items-center gap-1">
                    <Building className="size-3" />
                    {selected.to}
                  </p>
                </div>

                {/* Date and category */}
                <div>
                  <p className="text-xs text-muted-foreground mb-0.5 flex items-center gap-1">
                    <Calendar className="size-3" />
                    تاریخ
                  </p>
                  <p className="font-medium text-sm">{toPersianDigits(selected.date)}</p>
                  {selected.receivedDate && selected.receivedDate !== selected.date && (
                    <p className="text-[11px] text-muted-foreground mt-0.5">
                      دریافت: {toPersianDigits(selected.receivedDate)}
                    </p>
                  )}
                </div>
                <div>
                  <p className="text-xs text-muted-foreground mb-0.5">دسته / پیوست</p>
                  <p className="font-medium text-sm">{selected.category}</p>
                  <p className="text-[11px] text-muted-foreground mt-0.5">
                    {faNum(selected.attachments)} پیوست
                  </p>
                </div>
              </div>

              {/* Body */}
              <div className="flex-1 overflow-y-auto p-5">
                <p className="text-sm leading-loose whitespace-pre-line text-foreground/90">{selected.body}</p>
              </div>

              {/* Actions */}
              <div className="flex items-center gap-2 p-4 border-t bg-muted/20">
                <Button size="sm" variant="outline">
                  <Eye className="size-4" />
                  مشاهده پیوست
                </Button>
                <Button size="sm" variant="outline">
                  <Forward className="size-4" />
                  ارجاع
                </Button>
                <Button size="sm" className="mr-auto">
                  <Reply className="size-4" />
                  پاسخ
                </Button>
              </div>
            </CardContent>
          </Card>
        </div>
      )}
    </div>
  );
}
