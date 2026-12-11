from pathlib import Path
import re


def write_keyboard(target, source):
    if not isinstance(source, str) or not re.fullmatch(r"[A-Za-z0-9_-]+(\+[A-Za-z0-9_-]+)?", source):
        raise ValueError("Origem XKB inválida.")
    layout, _, variant = source.partition("+")
    config = target / "etc/X11/xorg.conf.d/00-keyboard.conf"
    config.write_text(
        'Section "InputClass"\n'
        '    Identifier "system-keyboard"\n'
        '    MatchIsKeyboard "on"\n'
        '    Option "XkbModel" "pc105"\n'
        f'    Option "XkbLayout" "{layout}"\n'
        f'    Option "XkbVariant" "{variant}"\n'
        'EndSection\n'
    )


def run():
    import libcalamares

    try:
        storage = libcalamares.globalstorage
        root = storage.value("rootMountPoint")
        if not isinstance(root, str) or not re.fullmatch(r"/tmp/calamares-root-[A-Za-z0-9_-]+", root):
            raise ValueError("Raiz do sistema instalado indisponível.")
        target = Path(root)
        if not target.is_mount():
            raise ValueError("Raiz do sistema instalado não está montada.")
        write_keyboard(target, storage.value("prataKeyboard"))
    except (OSError, ValueError) as error:
        return "Configuração de teclado interrompida", str(error)
    return None
