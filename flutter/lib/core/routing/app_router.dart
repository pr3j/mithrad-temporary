enum AppRoute {
  splash('/'),
  setup('/setup'),
  unlock('/unlock'),
  authChain('/auth-chain'),
  recovery('/recovery'),
  vault('/vault'),
  search('/search'),
  generator('/generator'),
  security('/security'),
  settings('/settings'),
  trash('/trash'),
  importExport('/import-export'),
  panic('/panic'),
  entryHistory('/entry-history'),
  attachments('/attachments'),
  emergency('/emergency'),
  tierAccess('/tier-access'),
  securityChain('/security-chain'),
  pinGate('/pin-gate'),
  themeEditor('/theme-editor'),
  patternInput('/pattern-input'),
  entryTypePicker('/entry-type-picker'),
  breachCheck('/breach-check'),
  totpLive('/totp-live'),
  markdownNotes('/markdown-notes'),
  analytics('/analytics'),
  familyVaults('/family-vaults'),
  forgotPassword('/forgot-password');

  final String path;
  const AppRoute(this.path);
}
