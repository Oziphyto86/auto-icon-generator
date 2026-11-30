#!/bin/bash

# ============================================
# GENERADOR DE RECURSOS PARA CORDOVA ANDROID 13+
# Auto-genera fondo adaptativo desde icon.png
# + Iconos round, notificación y Play Store
# + Splash con logo reducido (sin recorte)
# + Splash en la ruta que usa config.xml
# + FIX halos: premultiply/unpremultiply
#   compatible con ImageMagick 6 y 7
# ============================================

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

ICON_DIR="resources/android/icon"
SPLASH_DIR="resources/android/splash"
SPLASH_NATIVE_DIR="res/screen/android"
DRAWABLE_DIR="resources/android/drawable"
VALUES_DIR="resources/android/values"
PLAYSTORE_ICON="playstore-icon.png"

SPLASH_LOGO_PCT=42

# ── Premultiply/unpremultiply según versión de ImageMagick ──
PREMULT=()
UNPREMULT=()
IM_MAJOR=0
IM_LABEL=""

detect_im_version() {
    if command -v magick &> /dev/null; then
        IM_MAJOR=7
        IM_LABEL="ImageMagick 7"
        PREMULT=(-alpha premultiply)
        UNPREMULT=(-alpha unpremultiply)
    else
        IM_MAJOR=6
        IM_LABEL="ImageMagick 6"
        PREMULT=(-channel RGB -fx "u*u.a" +channel)
        UNPREMULT=(-channel RGB -fx "u.a>0 ? u/u.a : 0" +channel)
    fi
    echo -e "${CYAN}ℹ ${IM_LABEL} detectado${NC}"
    echo -e "${CYAN}  Premultiply:   ${PREMULT[*]}${NC}"
    echo -e "${CYAN}  Unpremultiply: ${UNPREMULT[*]}${NC}"
}

error_exit() {
    echo -e "${RED}ERROR: $1${NC}"
    echo -e "${YELLOW}Coloca al menos 'icon.png' (tu logo) en la raíz del proyecto.${NC}"
    exit 1
}

check_dependencies() {
    command -v convert &> /dev/null || error_exit "Instala ImageMagick: sudo apt-get install imagemagick"
    command -v bc      &> /dev/null || error_exit "Instala bc: sudo apt-get install bc"
}

check_source_image() {
    [ -f "icon.png" ] || error_exit "No se encontró 'icon.png' en la raíz del proyecto."
    echo -e "${GREEN}✓ icon.png encontrado${NC}"
    if [ -f "icon_background.png" ]; then
        echo -e "${GREEN}✓ icon_background.png encontrado (se usará como fondo)${NC}"
        BG_MODE="custom"
    else
        echo -e "${CYAN}ℹ No hay icon_background.png → se generará automáticamente desde icon.png${NC}"
        BG_MODE="auto"
    fi
}

clean_previous_resources() {
    echo -e "${CYAN}Limpiando recursos anteriores...${NC}"
    rm -rf "$ICON_DIR" "$SPLASH_DIR" "$SPLASH_NATIVE_DIR" "$DRAWABLE_DIR" "$VALUES_DIR"
    rm -f "$PLAYSTORE_ICON"
    echo -e "${GREEN}✓ Limpio${NC}"
}

create_directory_structure() {
    mkdir -p "$ICON_DIR"/mipmap-{ldpi,mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}
    mkdir -p "$SPLASH_DIR"
    mkdir -p "$SPLASH_NATIVE_DIR"
    mkdir -p "$DRAWABLE_DIR"/drawable-{ldpi,mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}
    mkdir -p "$VALUES_DIR"
}

get_background_color() {
    local lum
    lum=$(convert icon.png -resize 1x1\! -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null)
    if [ -z "$lum" ]; then echo "#000000"; return; fi

    if (( $(echo "$lum > 0.75" | bc -l) )); then
        echo "#000000"
        return
    fi

    local hex
    hex=$(convert icon.png -resize 1x1\! -format "%[hex:p{0,0}]" info: 2>/dev/null)
    if [ -z "$hex" ] || [ "${#hex}" -lt 6 ]; then
        echo "#000000"
    else
        echo "#${hex:0:6}"
    fi
}

generate_adaptive_layers() {
    echo -e "${CYAN}Generando capas adaptativas...${NC}"

    declare -A canvas_by_density=(
        ["ldpi"]="108"
        ["mdpi"]="162"
        ["hdpi"]="216"
        ["xhdpi"]="324"
        ["xxhdpi"]="432"
        ["xxxhdpi"]="648"
    )

    local auto_bg
    if [ "$BG_MODE" = "auto" ]; then
        auto_bg=$(get_background_color)
        echo -e "${CYAN}  → Color de fondo auto-detectado: ${auto_bg}${NC}"
    fi

    for density in "${!canvas_by_density[@]}"; do
        local full=${canvas_by_density[$density]}
        local canvas="${full}x${full}"
        local safe
        safe=$(echo "$full * 0.78" | bc | awk '{printf "%.0f", $0}')

        local fg="$ICON_DIR/mipmap-${density}/ic_launcher_foreground.png"
        local bg="$ICON_DIR/mipmap-${density}/ic_launcher_background.png"

        echo "  ${density} (${canvas}, safe-zone ${safe}px)"

        convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
                -resize "${safe}x${safe}" "${UNPREMULT[@]}" \
                -background none -gravity center \
                -extent "$canvas" \
                "$fg"

        if [ "$BG_MODE" = "custom" ]; then
            convert icon_background.png "${PREMULT[@]}" -virtual-pixel transparent \
                    -resize "${canvas}!" "${UNPREMULT[@]}" \
                    -background none -gravity center -extent "$canvas" \
                    "$bg"
        else
            convert -size "$canvas" "xc:${auto_bg}" "$bg"
        fi
    done
    echo -e "${GREEN}✓ Capas adaptativas generadas${NC}"
}

generate_legacy_icons() {
    echo -e "${CYAN}Generando iconos legacy + round...${NC}"
    declare -A sizes=( ["ldpi"]="36" ["mdpi"]="48" ["hdpi"]="72" ["xhdpi"]="96" ["xxhdpi"]="144" ["xxxhdpi"]="192" )
    for d in "${!sizes[@]}"; do
        local s="${sizes[$d]}"

        convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
                -resize "${s}x${s}" "${UNPREMULT[@]}" \
                -background none -gravity center \
                -extent "${s}x${s}" "$ICON_DIR/mipmap-${d}/ic_launcher.png"

        convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
                -resize "${s}x${s}" "${UNPREMULT[@]}" \
                -background none -gravity center \
                -extent "${s}x${s}" \
                \( -size "${s}x${s}" xc:none -fill white \
                   -draw "circle $((s/2)),$((s/2)) $((s/2)),0" \) \
                -compose DstIn -composite \
                "$ICON_DIR/mipmap-${d}/ic_launcher_round.png"
    done
    echo -e "${GREEN}✓ Iconos legacy + round generados${NC}"
}

generate_splash_screens() {
    echo -e "${CYAN}Generando splash screens (logo fit, sin recorte)...${NC}"

    local a12_logo=$(( 1152 * SPLASH_LOGO_PCT / 100 ))
    convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
            -resize "${a12_logo}x${a12_logo}>" "${UNPREMULT[@]}" \
            -background "#000000" -gravity center \
            -extent "1152x1152" "$SPLASH_DIR/splash.png"

    cp "$SPLASH_DIR/splash.png" "$SPLASH_NATIVE_DIR/splash.png"

    declare -A sizes=(
        ["land-ldpi"]="320x200"    ["land-mdpi"]="480x320"
        ["land-hdpi"]="800x480"    ["land-xhdpi"]="1280x720"
        ["land-xxhdpi"]="1600x960" ["land-xxxhdpi"]="1920x1280"
        ["port-ldpi"]="200x320"    ["port-mdpi"]="320x480"
        ["port-hdpi"]="480x800"    ["port-xhdpi"]="720x1280"
        ["port-xxhdpi"]="960x1600" ["port-xxxhdpi"]="1280x1920"
    )

    for n in "${!sizes[@]}"; do
        local dim="${sizes[$n]}"
        local w="${dim%x*}"
        local h="${dim#*x}"
        local smaller=$(( w < h ? w : h ))
        local logo=$(( smaller * SPLASH_LOGO_PCT / 100 ))

        convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
                -resize "${logo}x${logo}>" "${UNPREMULT[@]}" \
                -background "#000000" -gravity center \
                -extent "${dim}" "$SPLASH_DIR/splash-${n}.png"
    done

    echo -e "${GREEN}✓ Splash generadas (${SPLASH_LOGO_PCT}% del lado menor, sin recorte)${NC}"
}

generate_playstore_icon() {
    echo -e "${CYAN}Generando icon Play Store (512×512)...${NC}"
    convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
            -resize "512x512>" "${UNPREMULT[@]}" \
            -background "#000000" -gravity center \
            -extent "512x512" "$PLAYSTORE_ICON"
    echo -e "${GREEN}✓ Icon Play Store: ${PLAYSTORE_ICON}${NC}"
}

generate_notification_icons() {
    echo -e "${CYAN}Generando iconos de notificación...${NC}"
    declare -A sizes=( ["ldpi"]="18" ["mdpi"]="24" ["hdpi"]="36" ["xhdpi"]="48" ["xxhdpi"]="72" ["xxxhdpi"]="96" )
    for d in "${!sizes[@]}"; do
        local s="${sizes[$d]}"
        convert icon.png "${PREMULT[@]}" -virtual-pixel transparent \
                -resize "${s}x${s}" "${UNPREMULT[@]}" \
                -background none -gravity center \
                -extent "${s}x${s}" -fill white -colorize 100 \
                "$DRAWABLE_DIR/drawable-${d}/ic_stat_notification.png"
    done
    echo -e "${GREEN}✓ Iconos de notificación generados${NC}"
    echo -e "${YELLOW}  ⚠ Si icon.png tiene fondo sólido (no transparente), el silueteado${NC}"
    echo -e "${YELLOW}    saldrá como cuadrado blanco. En ese caso, proporciona un${NC}"
    echo -e "${YELLOW}    'icon_notification.png' con logo aislado sobre transparente.${NC}"
}

create_colors_file() {
    cat > "$VALUES_DIR/colors.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_background">#000000</color>
    <color name="ic_launcher_background">#000000</color>
    <color name="notification_color">#00e5ff</color>
</resources>
EOF
}

show_summary() {
    echo -e "\n${GREEN}✓ Generación completada${NC}"
    echo "  ImageMagick         : ${IM_LABEL}"
    echo "  Iconos legacy       : $(find "$ICON_DIR" -name 'ic_launcher.png' 2>/dev/null | wc -l)"
    echo "  Iconos round        : $(find "$ICON_DIR" -name 'ic_launcher_round.png' 2>/dev/null | wc -l)"
    echo "  Background layers   : $(find "$ICON_DIR" -name 'ic_launcher_background.png' 2>/dev/null | wc -l)"
    echo "  Foreground layers   : $(find "$ICON_DIR" -name 'ic_launcher_foreground.png' 2>/dev/null | wc -l)"
    echo "  Splash (recursos)   : $(find "$SPLASH_DIR" -name '*.png' 2>/dev/null | wc -l)"
    echo "  Splash (config.xml) : $SPLASH_NATIVE_DIR/splash.png"
    echo "  Notif. icons        : $(find "$DRAWABLE_DIR" -name 'ic_stat_notification.png' 2>/dev/null | wc -l)"
    echo "  Play Store icon     : $PLAYSTORE_ICON"
    echo ""
    echo -e "${YELLOW}⚠ Copia esto dentro de <platform name=\"android\"> en config.xml:${NC}\n"

    echo -e "${CYAN}  <!-- Iconos adaptativos Cordova 13 -->${NC}"
    for d in ldpi mdpi hdpi xhdpi xxhdpi xxxhdpi; do
        echo "  <icon density=\"${d}\" background=\"resources/android/icon/mipmap-${d}/ic_launcher_background.png\" foreground=\"resources/android/icon/mipmap-${d}/ic_launcher_foreground.png\" />"
    done
    echo ""
    echo -e "${CYAN}  <!-- Iconos round legacy -->${NC}"
    for d in ldpi mdpi hdpi xhdpi xxhdpi xxxhdpi; do
        echo "  <icon density=\"${d}\" src=\"resources/android/icon/mipmap-${d}/ic_launcher_round.png\" />"
    done
    echo ""
    echo -e "${CYAN}  <!-- Splash legacy (Android < 12 fallback) -->${NC}"
    for n in land-ldpi land-mdpi land-hdpi land-xhdpi land-xxhdpi land-xxxhdpi \
             port-ldpi port-mdpi port-hdpi port-xhdpi port-xxhdpi port-xxxhdpi; do
        echo "  <splash density=\"${n}\" src=\"resources/android/splash/splash-${n}.png\" />"
    done
    echo ""
    echo -e "${CYAN}  <!-- Splash Android 12+ -->${NC}"
    echo "  <!-- <preference name=\"AndroidWindowSplashScreenAnimatedIcon\" value=\"res/screen/android/splash.png\" /> -->"
    echo ""
    echo -e "${CYAN}  <!-- Notification icon -->${NC}"
    echo "  <!-- En el código: smallIcon: 'res://ic_stat_notification' -->"
    echo ""
    echo -e "${CYAN}  <!-- Play Store icon -->${NC}"
    echo "  <!-- Subir ${PLAYSTORE_ICON} manualmente a Google Play Console -->"
    echo ""
    echo -e "${GREEN}Luego ejecuta:${NC}"
    echo "  cordova clean android && cordova build android"
}

# ===== MAIN =====
clear
check_dependencies
detect_im_version
check_source_image
clean_previous_resources
create_directory_structure
generate_legacy_icons
generate_adaptive_layers
generate_splash_screens
generate_playstore_icon
generate_notification_icons
create_colors_file
show_summary
