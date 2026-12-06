// The pure half of the capture guard: which focused window is a screenshot tool's.

/** satty's class is com.gabm.satty. */
export const isCaptureWindow = (c: { class: string; title: string } | null | undefined): boolean =>
  !!c && c.class === "com.gabm.satty"
