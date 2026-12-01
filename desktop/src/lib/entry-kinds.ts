// src/lib/entry-kinds.ts
// Central definition of every entry kind: icon name (from Lucide), display
// name, which fields are rendered, and any kind-specific custom field
// templates that are pre-added when you create one.
//
// Keeping this in one place means adding a new entry type in the future is
// a single edit here rather than changes scattered across 5 components.

import type { EntryKind } from "./tauri-bridge";

export interface KindMeta {
  kind: EntryKind;
  label: string;
  description: string;
  iconName: string; // Lucide icon component name
  color: string; // Tailwind text class
  /** Field groups shown in the form for this kind. */
  fields: {
    username: boolean; // "Username" or kind-specific label
    usernameLabel: string;
    password: boolean;
    passwordLabel: string;
    url: boolean;
    notes: boolean;
  };
  /** Pre-populated custom fields for kinds that have structured extras. */
  customFieldTemplates: {
    label: string;
    kind: "text" | "hidden" | "boolean";
  }[];
}

export const KIND_META: Record<EntryKind, KindMeta> = {
  login: {
    kind: "login",
    label: "Login",
    description: "Username + password for a website or app",
    iconName: "KeyRound",
    color: "text-vault-accent",
    fields: {
      username: true,
      usernameLabel: "Username / Email",
      password: true,
      passwordLabel: "Password",
      url: true,
      notes: true,
    },
    customFieldTemplates: [],
  },
  credit_card: {
    kind: "credit_card",
    label: "Credit Card",
    description: "Card number, expiry, CVV, and holder name",
    iconName: "CreditCard",
    color: "text-blue-400",
    fields: {
      username: true,
      usernameLabel: "Cardholder Name",
      password: true,
      passwordLabel: "CVV",
      url: false,
      notes: true,
    },
    customFieldTemplates: [
      { label: "Card Number", kind: "hidden" },
      { label: "Expiry Date", kind: "text" },
      { label: "Billing Address", kind: "text" },
      { label: "Bank / Issuer", kind: "text" },
      { label: "PIN", kind: "hidden" },
    ],
  },
  identity: {
    kind: "identity",
    label: "Identity",
    description: "Personal info, ID documents, address",
    iconName: "IdCard",
    color: "text-green-400",
    fields: {
      username: true,
      usernameLabel: "Full Name",
      password: false,
      passwordLabel: "",
      url: false,
      notes: true,
    },
    customFieldTemplates: [
      { label: "Date of Birth", kind: "text" },
      { label: "Email", kind: "text" },
      { label: "Phone", kind: "text" },
      { label: "Address", kind: "text" },
      { label: "Passport Number", kind: "hidden" },
      { label: "National ID", kind: "hidden" },
      { label: "Driver License", kind: "hidden" },
    ],
  },
  ssh_key: {
    kind: "ssh_key",
    label: "SSH Key",
    description: "Public + private key pair for server access",
    iconName: "Terminal",
    color: "text-orange-400",
    fields: {
      username: true,
      usernameLabel: "Host / Server",
      password: true,
      passwordLabel: "Passphrase (if any)",
      url: false,
      notes: true,
    },
    customFieldTemplates: [
      { label: "Public Key", kind: "text" },
      { label: "Private Key", kind: "hidden" },
      { label: "Key Type", kind: "text" },
      { label: "Fingerprint", kind: "text" },
    ],
  },
  secure_note: {
    kind: "secure_note",
    label: "Secure Note",
    description: "Encrypted text note with no credential fields",
    iconName: "FileText",
    color: "text-purple-400",
    fields: {
      username: false,
      usernameLabel: "",
      password: false,
      passwordLabel: "",
      url: false,
      notes: true,
    },
    customFieldTemplates: [],
  },
  folder: {
    kind: "folder",
    label: "Folder",
    description: "Organise entries by group (no secrets stored)",
    iconName: "Folder",
    color: "text-yellow-400",
    fields: {
      username: false,
      usernameLabel: "",
      password: false,
      passwordLabel: "",
      url: false,
      notes: true,
    },
    customFieldTemplates: [],
  },
};

export const ALL_KINDS: KindMeta[] = Object.values(KIND_META);

export function kindMeta(kind: EntryKind): KindMeta {
  return KIND_META[kind] ?? KIND_META.login;
}
