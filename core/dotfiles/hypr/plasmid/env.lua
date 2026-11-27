local api = require("plasmid.api")
api.config({ env = {
  XCURSOR_SIZE = "24",
  QT_QPA_PLATFORM = "wayland;xcb",
  QT_QPA_PLATFORMTHEME = "qt6ct",
  XDG_CURRENT_DESKTOP = "Hyprland",
  XDG_SESSION_TYPE = "wayland",
  -- XWayland se mantiene (IGV, RStudio, Java)
  _JAVA_AWT_WM_NONREPARENTING = "1",
} })
