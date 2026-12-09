.DEFAULT_GOAL := check
.PHONY: check inventory preflight rootfs packages kernel stage4 iso test release promote
export BUILD_ROOT COMMIT STAGE3 GENTOO_KEYRING GENTOO_REPO KERNEL_ARCHIVES
export RELEASE_KEY RELEASE_KEYRING RELEASE_GNUPGHOME NVIDIA_LICENSE CPU_FLAGS_X86
export RUN K3_EXPERIMENT QA_REPORT

check:
	@bash tests/personal/check.sh

inventory:
	@bash build/workstation-inventory.sh "$(OUT)"

preflight rootfs packages kernel stage4 iso test release promote:
	@bash build/personal-build.sh $@
