# Módulo brand: identidad Plasmid

Objetivo: que el sistema se vea y se llame Plasmid (arranque, login, terminal, apps), sin romper apt ni las actualizaciones de Ubuntu.
`./install.sh add brand`. Todo lo que toca `/etc`, `/usr` o `/boot` pide confirmación explícita (sudo solo entonces); `--dry-run` lo muestra sin tocar nada.
No interactivo: `BRAND_ACCEPT=identity,motd,snap,plymouth,initramfs,grub,updategrub,greetd` (o `all`). `--yes` NO concede nada del sistema.

## Qué toca /etc, /usr y /boot (todo con copia previa en `~/.local/share/plasmid/brand-backup/`)

| Pieza | Ficheros |
|---|---|
| Identidad | `/etc/os-release` (pasa de symlink a fichero propio), `/etc/lsb-release` (solo `DISTRIB_DESCRIPTION`), `/etc/issue`, `/etc/issue.net` |
| Reaplicado | `/usr/local/lib/plasmid/brand-reapply` (de root), `/etc/apt/apt.conf.d/99plasmid-brand` (`DPkg::Post-Invoke ... \|\| true`), `/etc/plasmid/brand.conf` |
| MOTD | `chmod -x` de `/etc/update-motd.d/*` (modos guardados), `/etc/update-motd.d/00-plasmid`, `/etc/default/motd-news` (`ENABLED=0`), `/etc/legal`, `pro config set apt_news=false` si existe `pro` |
| snapd | solo si no hay snaps de aplicaciones: `apt-get purge snapd` + `/etc/apt/preferences.d/99-plasmid-nosnap` (`Pin-Priority: -10`). Con snaps instalados no se toca y se avisa |
| Plymouth | `/usr/share/plymouth/themes/plasmid/*`, `update-alternatives default.plymouth` (valor anterior guardado), `update-initramfs -u` (pregunta aparte) |
| GRUB | `/boot/grub/themes/plasmid/*`, `/etc/default/grub.d/99-plasmid.cfg` (`GRUB_DISTRIBUTOR`, `GRUB_THEME`, timeout 3, añade `quiet splash` sin pisar tus parámetros), `update-grub` (pregunta aparte). `/etc/default/grub` nunca se edita |
| greetd | `/etc/greetd/config.toml` (tuigreet: saludo `plasmid`, colores, `--asterisks --remember --time`) |

Espacio de usuario (sin sudo): `fastfetch` (logo helicoidal), plantillas matugen (`brand-gtk.css`, `brand-qt.conf`) y un bloque `plasmid-brand` en `~/.config/matugen/config.toml`, `gtk-3.0|4.0/{gtk.css,settings.ini}`, `qt5ct|qt6ct`, `~/.config/gnome-initial-setup-done`, y `plasmid-theme-apply` (colores, iconos Papirus-Dark, cursor Bibata/Breeze, `gsettings`, aviso a las apps). Si existe un `neofetch/config.conf` con logo Ubuntu se aparta (queda en el respaldo).

## Por qué NO se cambia `ID=ubuntu`
`apt`, `do-release-upgrade`, `unattended-upgrades`, `ubuntu-drivers`, `needrestart`, PPAs y muchos scripts deciden con `ID`/`ID_LIKE` y `VERSION_CODENAME`. Con `ID=plasmid` se rompen o se niegan a actuar. Por eso solo se cambian `NAME` y `PRETTY_NAME` (lo que ven usuarios y fastfetch). `lsb_release -cs`, `VERSION*`, `UBUNTU_CODENAME`, `DISTRIB_ID`, `DISTRIB_CODENAME` y todo `/etc/apt` quedan intactos (lo comprueba `brand/tests/brand.test.sh`). `/usr/lib/os-release` es de `base-files` y no se toca; el hook de apt rehace `/etc/os-release` si una actualización vuelve a crear el symlink.

## Qué NO se cambia
`ID`, `ID_LIKE`, `VERSION`, repositorios, kernel, nombres de paquetes, rutas EFI (`/boot/efi/EFI/ubuntu`; no se reinstala GRUB). Aviso: `GRUB_DISTRIBUTOR=Plasmid` cambia los títulos del menú; si algún `grub-install` posterior derivase el id de bootloader de ese valor, podría aparecer una entrada EFI nueva (no verificado en hardware; se borraría con `efibootmgr`). Los textos de licencia/soporte de `HOME_URL` etc. se dejan: son los reales de la base.
Las piezas Plymouth (`plasmid.script`) y el tema GRUB no se han podido probar en un arranque real desde el repo: probar primero en una VM.

## Revertir
`./install.sh remove brand` (pide confirmación para lo del sistema): restaura los ficheros desde el respaldo, devuelve el symlink de os-release, los modos del MOTD, `default.plymouth`, quita el hook de apt y el bloque matugen, y ofrece regenerar initramfs/GRUB. snapd purgado no se reinstala (`sudo apt install snapd` y borra el pin si lo quieres).
Si un `core` reinstalado reescribe `/etc/greetd/config.toml`, vuelve a ejecutar `./install.sh add brand`.

## Pruebas
`bash brand/tests/brand.test.sh`: sandbox con `BRAND_ROOT` temporal (los hooks aceptan ese prefijo; las órdenes del sistema solo se anotan en `$BRAND_ROOT/.brand-cmds.log`). Los PNG se regeneran con `python3 brand/tools/gen-assets.py`.
