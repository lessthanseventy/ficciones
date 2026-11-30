// The pure half of the hub's keys: which close it and which are the terminal's.

export type HubKey = "escape" | "q" | "other"

/**
 * While the companion's terminal has the focus every key is its own, Esc and q included; the hub
 * then closes only on Super+N (a Hyprland bind, never seen here) or a click outside.
 */
export const hubKey = (terminalFocused: boolean, key: HubKey): "close" | "pass" =>
  !terminalFocused && key !== "other" ? "close" : "pass"
