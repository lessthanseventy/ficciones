// The pure half of the capture guard: which focused window is a screenshot tool's.

/** flameshot's overlay has an empty class and the title "flameshot"; satty's class is com.gabm.satty. */
export const isCaptureWindow = (c: { class: string; title: string } | null | undefined): boolean =>
  !!c && (c.title === "flameshot" || c.class === "com.gabm.satty")
