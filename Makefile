.DEFAULT_GOAL := check
.PHONY: check test-secure-boot inventory preflight rootfs plan-packages packages kernel stage4 iso test release promote
export BUILD_ROOT COMMIT STAGE3 GENTOO_KEYRING GENTOO_REPO KERNEL_ARCHIVES
export RELEASE_KEY RELEASE_KEYRING RELEASE_GNUPGHOME NVIDIA_LICENSE CPU_FLAGS_X86
export RUN K3_EXPERIMENT QA_REPORT PRATA_APPROVED_PLAN_DIR
export PRATA_BINPKG_TRUST PRATA_EXTRA_TARGET_ATOMS PRATA_RETRY_PHASE
export PRATA_NETWORK_POLICY PRATA_DISTFILES_BUNDLE PRATA_REFERENCE_CANDIDATE
export PRATA_REFERENCE_ARCHIVE
export PRATA_BOOT_MODE PRATA_RECOVERED_UNSQUASHFS
export SECURE_BOOT SB_EFI_KEY SB_EFI_CERT SB_MODULE_KEY SB_MODULE_CERT SB_STUB SB_REFIND SB_REUSE_CANDIDATE SB_REUSE_LIVE SB_REUSE_RECOVERY

check:
	@bash tests/personal/check.sh

test-secure-boot:
	@bash tests/personal/check-secure-artifacts.sh
	@bash tests/personal/secure-boot-ovmf.sh "$(OUT)"

inventory:
	@bash build/workstation-inventory.sh "$(OUT)"

preflight rootfs plan-packages packages kernel stage4 iso test release promote:
	@bash build/personal-build.sh $@
