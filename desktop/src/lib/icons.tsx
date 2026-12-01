// src/lib/icons.tsx
// Central icon library for Mithrad.
//
// All icons are Font Awesome Free (solid + regular + brands).
// Every component imports from HERE rather than directly from lucide-react,
// so swapping icon libraries in the future is a single-file change.
//
// Usage:
// import { IconLock, IconCopy } from "../lib/icons";
// <Lock className="w-4 h-4" />
//
// The `className` prop accepts Tailwind classes for sizing/colour just as
// Lucide icons do, the wrapper converts `w-*` / `h-*` to a pixel size and
// `text-*` to a colour via CSS inheritance.

import React from "react";
import { FontAwesomeIcon } from "@fortawesome/react-fontawesome";
import type { SizeProp } from "@fortawesome/fontawesome-svg-core";

// Solid icons
import {
  faArrowLeft,
  faArrowRight,
  faArrowRotateLeft,
  faCheck,
  faXmark,
  faPlus,
  faMinus,
  faEye,
  faEyeSlash,
  faCopy,
  faPaste,
  faLock,
  faLockOpen,
  faKey,
  faShield,
  faShieldHalved,
  faTrash,
  faPen,
  faPencil,
  faStar,
  faGlobe,
  faClock,
  faCalendar,
  faHistory,
  faGear,
  faWrench,
  faScrewdriverWrench,
  faSearch,
  faFilter,
  faMagnifyingGlass,
  faUpload,
  faDownload,
  faFileArrowDown,
  faFolder,
  faFolderOpen,
  faFolderPlus,
  faFolderMinus,
  faFile,
  faFileLines,
  faFilePen,
  faFileZipper,
  faTerminal,
  faCreditCard,
  faIdCard,
  faUsers,
  faCrown,
  faFingerprint,
  faPaperclip,
  faImage,
  faPlane,
  faTriangleExclamation,
  faCircleExclamation,
  faCircleInfo,
  faBolt,
  faDice,
  faHashtag,
  faShuffle,
  faVolumeHigh,
  faRotate,
  faArrowsRotate,
  faChevronRight,
  faChevronDown,
  faChevronUp,
  faChevronLeft,
  faSquareCheck,
  faSquare as faSolidSquare,
  faDeleteLeft,
  faRightToBracket,
  faRightFromBracket,
  faHardDrive,
  faDatabase,
  faLifeRing,
  faCircleQuestion,
  faBars,
  faEllipsisVertical,
  faEllipsis,
  faSun,
  faMoon,
  faDisplay,
  faLayerGroup,
  faThumbtack,
  faArrowUpRightFromSquare,
  faExternalLinkAlt,
  faClockRotateLeft,
  faQrcode,
  faCamera,
  faCircleCheck,
  faBarChart,
  faChartBar,
  faWandMagicSparkles,
  faUserShield,
  faExpand,
  faCompress,
  faPaintBrush,
  faPalette,
  faBan,
  faPlay,
  faTag,
  faVault,
  faChartLine,
  faHeartPulse,
  faCirclePlay,
} from "@fortawesome/free-solid-svg-icons";

import {
  faSquare as faRegularSquare,
  faStar as faRegularStar,
} from "@fortawesome/free-regular-svg-icons";
import { faApple, faGithub } from "@fortawesome/free-brands-svg-icons";

// Icon wrapper
// Translates Tailwind-style className (w-4 h-4 text-red-500) into FA props.
// Size is inferred from the first w-* class found. Colour inherits from CSS.

type IconDef = Parameters<typeof FontAwesomeIcon>[0]["icon"];

function Icon({ icon, className = "" }: { icon: IconDef; className?: string }) {
  // Infer size from w-* class. Anything not recognised defaults to "1em".
  const sizeMap: Record<string, string> = {
    "w-2.5": "0.625rem",
    "w-3": "0.75rem",
    "w-3.5": "0.875rem",
    "w-4": "1rem",
    "w-5": "1.25rem",
    "w-6": "1.5rem",
    "w-8": "2rem",
    "w-10": "2.5rem",
    "w-12": "3rem",
    "w-16": "4rem",
  };
  const wMatch = className.match(/\bw-[\d.]+\b/);
  const size = wMatch ? (sizeMap[wMatch[0]] ?? "1em") : "1em";

  // Strip w-* and h-* from className (they don't apply to SVG elements
  // naturally); keep everything else (text-*, shrink-*, etc.)
  const rest = className.replace(/\b[wh]-[\d.]+\b/g, "").trim();

  return (
    <FontAwesomeIcon
      icon={icon}
      className={rest}
      style={{ width: size, height: size }}
    />
  );
}

// Named exports (Lucide-compatible names -> FA icons)

export const IconArrowLeft = (p: { className?: string }) => (
  <Icon icon={faArrowLeft} {...p} />
);
export const IconArrowRight = (p: { className?: string }) => (
  <Icon icon={faArrowRight} {...p} />
);
export const IconCheck = (p: { className?: string }) => (
  <Icon icon={faCheck} {...p} />
);
export const IconCheckCircle = (p: { className?: string }) => (
  <Icon icon={faCircleCheck} {...p} />
);
export const IconX = (p: { className?: string }) => (
  <Icon icon={faXmark} {...p} />
);
export const IconPlus = (p: { className?: string }) => (
  <Icon icon={faPlus} {...p} />
);
export const IconEye = (p: { className?: string }) => (
  <Icon icon={faEye} {...p} />
);
export const IconEyeOff = (p: { className?: string }) => (
  <Icon icon={faEyeSlash} {...p} />
);
export const IconCopy = (p: { className?: string }) => (
  <Icon icon={faCopy} {...p} />
);
export const IconLock = (p: { className?: string }) => (
  <Icon icon={faLock} {...p} />
);
export const IconUnlock = (p: { className?: string }) => (
  <Icon icon={faLockOpen} {...p} />
);
export const IconKey = (p: { className?: string }) => (
  <Icon icon={faKey} {...p} />
);
export const IconKeyRound = (p: { className?: string }) => (
  <Icon icon={faKey} {...p} />
);
export const IconShield = (p: { className?: string }) => (
  <Icon icon={faShield} {...p} />
);
export const IconShieldCheck = (p: { className?: string }) => (
  <Icon icon={faShieldHalved} {...p} />
);
export const IconShieldAlert = (p: { className?: string }) => (
  <Icon icon={faTriangleExclamation} {...p} />
);
export const IconTrash2 = (p: { className?: string }) => (
  <Icon icon={faTrash} {...p} />
);
export const IconEdit3 = (p: { className?: string }) => (
  <Icon icon={faPen} {...p} />
);
export const IconStar = (p: { className?: string; fill?: string }) => (
  <Icon icon={p.fill ? faStar : faRegularStar} className={p.className} />
);
export const IconPin = (p: { className?: string }) => (
  <Icon icon={faThumbtack} className={p.className} />
);
export const IconGlobe = (p: { className?: string }) => (
  <Icon icon={faGlobe} {...p} />
);
export const IconClock = (p: { className?: string }) => (
  <Icon icon={faClock} {...p} />
);
export const IconHistory = (p: { className?: string }) => (
  <Icon icon={faClockRotateLeft} {...p} />
);
export const IconQrcode = (p: { className?: string }) => (
  <Icon icon={faQrcode} {...p} />
);
export const IconCamera = (p: { className?: string }) => (
  <Icon icon={faCamera} {...p} />
);
export const IconRotateCcw = (p: { className?: string }) => (
  <Icon icon={faArrowRotateLeft} {...p} />
);
export const IconSettings = (p: { className?: string }) => (
  <Icon icon={faGear} {...p} />
);
export const IconWrench = (p: { className?: string }) => (
  <Icon icon={faWrench} {...p} />
);
export const IconSearch = (p: { className?: string }) => (
  <Icon icon={faMagnifyingGlass} {...p} />
);
export const IconFilter = (p: { className?: string }) => (
  <Icon icon={faFilter} {...p} />
);
export const IconUpload = (p: { className?: string }) => (
  <Icon icon={faUpload} {...p} />
);
export const IconDownload = (p: { className?: string }) => (
  <Icon icon={faDownload} {...p} />
);
export const IconFolder = (p: { className?: string }) => (
  <Icon icon={faFolder} {...p} />
);
export const IconFolderOpen = (p: { className?: string }) => (
  <Icon icon={faFolderOpen} {...p} />
);
export const IconFolderPlus = (p: { className?: string }) => (
  <Icon icon={faFolderPlus} {...p} />
);
export const IconFile = (p: { className?: string }) => (
  <Icon icon={faFile} {...p} />
);
export const IconFileText = (p: { className?: string }) => (
  <Icon icon={faFileLines} {...p} />
);
export const IconTerminal = (p: { className?: string }) => (
  <Icon icon={faTerminal} {...p} />
);
export const IconCreditCard = (p: { className?: string }) => (
  <Icon icon={faCreditCard} {...p} />
);
export const IconIdCard = (p: { className?: string }) => (
  <Icon icon={faIdCard} {...p} />
);
export const IconUsers = (p: { className?: string }) => (
  <Icon icon={faUsers} {...p} />
);
export const IconCrown = (p: { className?: string }) => (
  <Icon icon={faCrown} {...p} />
);
export const IconFingerprint = (p: { className?: string }) => (
  <Icon icon={faFingerprint} {...p} />
);
export const IconPaperclip = (p: { className?: string }) => (
  <Icon icon={faPaperclip} {...p} />
);
export const IconImage = (p: { className?: string }) => (
  <Icon icon={faImage} {...p} />
);
export const IconPlane = (p: { className?: string }) => (
  <Icon icon={faPlane} {...p} />
);
export const IconAlertTriangle = (p: { className?: string }) => (
  <Icon icon={faTriangleExclamation} {...p} />
);
export const IconAlertCircle = (p: { className?: string }) => (
  <Icon icon={faCircleExclamation} {...p} />
);
export const IconInfo = (p: { className?: string }) => (
  <Icon icon={faCircleInfo} {...p} />
);
export const IconZap = (p: { className?: string }) => (
  <Icon icon={faBolt} {...p} />
);
export const IconDice1 = (p: { className?: string }) => (
  <Icon icon={faDice} {...p} />
);
export const IconHash = (p: { className?: string }) => (
  <Icon icon={faHashtag} {...p} />
);
export const IconShuffle = (p: { className?: string }) => (
  <Icon icon={faShuffle} {...p} />
);
export const IconVolume2 = (p: { className?: string }) => (
  <Icon icon={faVolumeHigh} {...p} />
);
export const IconApple = (p: { className?: string }) => (
  <Icon icon={faApple} {...p} />
);
export const IconChevronRight = (p: { className?: string }) => (
  <Icon icon={faChevronRight} {...p} />
);
export const IconChevronDown = (p: { className?: string }) => (
  <Icon icon={faChevronDown} {...p} />
);
export const IconChevronUp = (p: { className?: string }) => (
  <Icon icon={faChevronUp} {...p} />
);
export const IconChevronLeft = (p: { className?: string }) => (
  <Icon icon={faChevronLeft} {...p} />
);
export const IconCheckSquare = (p: { className?: string }) => (
  <Icon icon={faSquareCheck} {...p} />
);
export const IconSquare = (p: { className?: string }) => (
  <Icon icon={faRegularSquare} {...p} />
);
export const IconDelete = (p: { className?: string }) => (
  <Icon icon={faDeleteLeft} {...p} />
);
export const IconLogIn = (p: { className?: string }) => (
  <Icon icon={faRightToBracket} {...p} />
);
export const IconLogOut = (p: { className?: string }) => (
  <Icon icon={faRightFromBracket} {...p} />
);
export const IconHardDrive = (p: { className?: string }) => (
  <Icon icon={faHardDrive} {...p} />
);
export const IconLifeBuoy = (p: { className?: string }) => (
  <Icon icon={faLifeRing} {...p} />
);
export const IconHelpCircle = (p: { className?: string }) => (
  <Icon icon={faCircleQuestion} {...p} />
);
export const IconSun = (p: { className?: string }) => (
  <Icon icon={faSun} {...p} />
);
export const IconMoon = (p: { className?: string }) => (
  <Icon icon={faMoon} {...p} />
);
export const IconMonitor = (p: { className?: string }) => (
  <Icon icon={faDisplay} {...p} />
);
export const IconLayers = (p: { className?: string }) => (
  <Icon icon={faLayerGroup} {...p} />
);
export const IconExternalLink = (p: { className?: string }) => (
  <Icon icon={faArrowUpRightFromSquare} {...p} />
);
export const IconBarChart2 = (p: { className?: string }) => (
  <Icon icon={faChartBar} {...p} />
);
export const IconWand2 = (p: { className?: string }) => (
  <Icon icon={faWandMagicSparkles} {...p} />
);
export const IconRefreshCw = (p: { className?: string }) => (
  <Icon icon={faArrowsRotate} {...p} />
);
export const IconGithub = (p: { className?: string }) => (
  <Icon icon={faGithub} {...p} />
);
export const IconDatabase = (p: { className?: string }) => (
  <Icon icon={faDatabase} {...p} />
);
export const IconPalette = (p: { className?: string }) => (
  <Icon icon={faPalette} {...p} />
);
export const IconBan = (p: { className?: string }) => (
  <Icon icon={faBan} {...p} />
);
export const IconSave = (p: { className?: string }) => (
  <Icon icon={faFileArrowDown} {...p} />
);

// Aliases for less obvious mappings
export const HardDriveDownload = IconHardDrive;
export const BarChart2 = IconBarChart2;
export const IconPlay = (p: { className?: string }) => (
  <Icon icon={faCirclePlay} {...p} />
);
export const IconTag = (p: { className?: string }) => (
  <Icon icon={faTag} {...p} />
);
export const IconTrendingUp = (p: { className?: string }) => (
  <Icon icon={faChartLine} {...p} />
);
export const IconActivity = (p: { className?: string }) => (
  <Icon icon={faHeartPulse} {...p} />
);
export const IconVault = (p: { className?: string }) => (
  <Icon icon={faVault} {...p} />
);
export const IconFileArchive = (p: { className?: string }) => (
  <Icon icon={faFileZipper} {...p} />
);
export const IconCalendar = (p: { className?: string }) => (
  <Icon icon={faCalendar} {...p} />
);
export const IconBadgeCheck = (p: { className?: string }) => (
  <Icon icon={faShieldHalved} {...p} />
);
