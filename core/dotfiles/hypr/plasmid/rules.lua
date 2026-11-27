local api = require("plasmid.api")
-- Ventanas de herramientas bio (XWayland/Java): flotantes por defecto.
api.rule({ match = { class = "IGV|igv|.*[Ii]gv.*" }, float = true })
