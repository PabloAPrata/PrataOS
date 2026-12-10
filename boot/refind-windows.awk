# Replace only the PrataOS-managed Windows entry and place it first.
$0 == "# BEGIN PRATA WINDOWS" {
    if (managed) exit 1
    managed = 1
    next
}
$0 == "# END PRATA WINDOWS" {
    if (!managed) exit 1
    managed = 0
    next
}
managed { next }
!inserted && /^[[:space:]]*menuentry[[:space:]]/ {
    print "# BEGIN PRATA WINDOWS"
    print "menuentry \"Windows Boot Manager\" {"
    print "    volume " partuuid
    print "    loader /EFI/Microsoft/Boot/bootmgfw.efi"
    print "}"
    print "# END PRATA WINDOWS"
    inserted = 1
}
{ print }
END { if (managed || !inserted) exit 1 }
