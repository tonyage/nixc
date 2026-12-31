{
  colorscheme,
  config,
  lib,
  pkgs,
  ...
}:

# COSMIC desktop theme generated from the colorscheme.
#
# The file is a COSMIC ThemeBuilder in RON, the format Settings → Appearance → Import/Export uses.
# Its fields follow libcosmic's cosmic-theme as used by COSMIC 1.12 (palette, then builder
# overrides); fields left out (fonts, icon theme, frosted options) take COSMIC's defaults.
# Layout and colour roles are modelled on catppuccin/cosmic-desktop.
#
# Switching imports it with `cosmic-settings appearance import`, but only when the file changes,
# so tweaks made in Settings afterwards survive rebuilds until the colorscheme changes again.
let
  inherit (colorscheme)
    normal
    bright
    gradients
    misc
    ;
  inherit (gradients) dark light;

  slug = colorscheme.name;
  name = with lib.strings; toUpper (substring 0 1 slug) + substring 1 (-1) slug;

  # "#rrggbb" -> "#RRGGBBFF", the hex form cosmic-theme reads for both Srgb and Srgba
  hex = c: ''"#${lib.toUpper (lib.removePrefix "#" c)}FF"'';
  some = c: "Some(${hex c})";
  fields = attrs: lib.concatStrings (lib.mapAttrsToList (k: v: "    ${k}: ${v},\n") attrs);
  paletteFields =
    attrs: lib.concatStrings (lib.mapAttrsToList (k: v: "        ${k}: ${hex v},\n") attrs);

  palette = {
    bright_red = bright.red;
    bright_green = bright.green;
    bright_orange = bright.orange;

    gray_1 = dark.black00;
    gray_2 = dark.black05;

    # Neutral ramp from black to white, used for surfaces, borders and text
    neutral_0 = dark.black;
    neutral_1 = dark.black00;
    neutral_2 = dark.black05;
    neutral_3 = dark.black10;
    neutral_4 = dark.black15;
    neutral_5 = dark.black20;
    neutral_6 = dark.black25;
    neutral_7 = dark.black90;
    neutral_8 = light.white00;
    neutral_9 = light.white20;
    neutral_10 = light.white90;

    # The accent colours offered in Settings → Appearance
    accent_blue = normal.blue;
    accent_indigo = bright.blue;
    accent_purple = normal.magenta;
    accent_pink = misc.pink;
    accent_red = normal.red;
    accent_orange = normal.orange;
    accent_yellow = normal.yellow;
    accent_green = normal.green;
    accent_warm_grey = light.white00;

    ext_warm_grey = dark.black90;
    ext_orange = bright.orange;
    ext_yellow = bright.yellow;
    ext_blue = normal.cyan;
    ext_purple = bright.magenta;
    ext_pink = misc.pink;
    ext_indigo = bright.blue;
  };

  theme = pkgs.writeText "${slug}.ron" ''
    (
        palette: Dark((
            name: "${name}",
    ${paletteFields palette}    )),
        spacing: (
            space_none: 0,
            space_xxxs: 4,
            space_xxs: 8,
            space_xs: 12,
            space_s: 16,
            space_m: 24,
            space_l: 32,
            space_xl: 48,
            space_xxl: 64,
            space_xxxl: 128,
        ),
        corner_radii: (
            radius_0: (0.0, 0.0, 0.0, 0.0),
            radius_xs: (4.0, 4.0, 4.0, 4.0),
            radius_s: (8.0, 8.0, 8.0, 8.0),
            radius_m: (16.0, 16.0, 16.0, 16.0),
            radius_l: (32.0, 32.0, 32.0, 32.0),
            radius_xl: (160.0, 160.0, 160.0, 160.0),
        ),
    ${
      fields {
        neutral_tint = "None";
        bg_color = some normal.black;
        primary_container_bg = some dark.black05;
        secondary_container_bg = some dark.black10;
        text_tint = some normal.white;
        accent = some normal.blue;
        success = some normal.green;
        warning = some normal.yellow;
        destructive = some normal.red;
        window_hint = some normal.blue;
        gaps = "(0, 8)";
        active_hint = "3";
      }
    })
  '';

  themeFile = ".config/cosmic/themes/${slug}.ron";
  stamp = "${config.xdg.stateHome}/cosmic-theme-${slug}";
in
{
  home.file.${themeFile}.source = theme;

  home.activation.cosmicTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ "$(cat ${lib.escapeShellArg stamp} 2>/dev/null)" != ${theme} ]; then
      if run ${pkgs.cosmic-settings}/bin/cosmic-settings appearance import ${lib.escapeShellArg "${config.home.homeDirectory}/${themeFile}"}; then
        run mkdir -p ${lib.escapeShellArg config.xdg.stateHome}
        run sh -c 'echo "$1" > "$2"' _ ${theme} ${lib.escapeShellArg stamp}
      else
        warnEcho "Couldn't import the ${name} COSMIC theme; import ~/${themeFile} in Settings → Appearance instead"
      fi
    fi
  '';
}
