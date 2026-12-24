#!/usr/bin/env bash

# Environment variables with the device and the bundle ids:
# export PYMOBILEDEVICE3_UDID=00000000-0000000000000000
# export LIVECONTAINER_APPID=com.kdt.livecontainer.randomizedaltstoreid
# export DEVLAUNCHER_APPID=<dev launcher bundle id>

set -e

echo 'Note: this script is for development builds.'
echo '      LiveContainer / base IPAs: ./build.sh ipa --ffmpeg  (optional: --flex, --patch)'
echo '      Build libFLEX only: ./build.sh ipa --buildonly --flex'
echo

if [ "$1" == "true" ];
then
    ./build.sh ipa --dev --release

else
    # Build, then copy to LiveContainer
    make clean
    make DEV=1 SIDELOAD=1

    # Substrate is found next to the tweak
    install_name_tool -change "/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate" \
                              "@rpath/CydiaSubstrate.framework/CydiaSubstrate" \
                              ".theos/obj/debug/Sparkle.dylib" 2>/dev/null || true

    # Close LiveContainer
    pymobiledevice3 developer dvt pkill "LiveContainer" --tunnel $PYMOBILEDEVICE3_UDID

    # Only the tweak is copied. The IPA in LiveContainer already has FFmpeg.
    pymobiledevice3 apps push $LIVECONTAINER_APPID .theos/obj/debug/Sparkle.dylib Documents/Tweaks/Sparkle

    # Open the app on the iPhone
    sleep 1
    pymobiledevice3 developer dvt launch --kill-existing --tunnel $PYMOBILEDEVICE3_UDID $DEVLAUNCHER_APPID
fi
