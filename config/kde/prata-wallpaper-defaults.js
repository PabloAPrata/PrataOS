// Apply the factory wallpaper once, leaving each user's choices editable.
{
    const wallpaper = "file:///usr/share/wallpapers/PrataOS-Xenon-2.png";
    desktops().forEach(function (desktop) {
        if (desktop.wallpaperPlugin !== "org.kde.image") {
            return;
        }
        desktop.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
        if (desktop.readConfig("Image", "") === "") {
            desktop.writeConfig("Image", wallpaper);
            desktop.reloadConfig();
        }
    });
}
