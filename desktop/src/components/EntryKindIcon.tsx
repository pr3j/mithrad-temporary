// src/components/EntryKindIcon.tsx
// Renders the Font Awesome icon for an entry kind.

import {
  IconKeyRound,
  IconCreditCard,
  IconIdCard,
  IconTerminal,
  IconFileText,
  IconFolder,
} from "../lib/icons";
import type { EntryKind } from "../lib/tauri-bridge";

const ICONS: Record<EntryKind, React.ComponentType<{ className?: string }>> = {
  login: IconKeyRound,
  credit_card: IconCreditCard,
  identity: IconIdCard,
  ssh_key: IconTerminal,
  secure_note: IconFileText,
  folder: IconFolder,
};

const COLORS: Record<EntryKind, string> = {
  login: "text-vault-accent",
  credit_card: "text-blue-400",
  identity: "text-green-400",
  ssh_key: "text-orange-400",
  secure_note: "text-purple-400",
  folder: "text-yellow-400",
};

interface Props {
  kind: EntryKind;
  className?: string;
}

export default function EntryKindIcon({ kind, className = "w-4 h-4" }: Props) {
  const Icon = ICONS[kind] ?? IconKeyRound;
  const color = COLORS[kind] ?? "text-vault-muted";
  return <Icon className={`${className} ${color} shrink-0`} />;
}
