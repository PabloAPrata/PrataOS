# Makefile — orquestrador fino sobre os scripts existentes.
# Nao implementa logica nova; apenas wrappers. Os alvos de build
# exigem a Gentoo Builder (root, hostname gentoo-builder) e falham
# rapidamente fora dela. Nao reconstrói ISOs nem binpkgs por padrao.
.PHONY: preflight check packages stage4 release

preflight:
	@bash build/preflight.sh

check: preflight

packages:
	@test -n "$(MODE)" -a -n "$(GROUP)" || { \
		echo 'Uso: make packages MODE=--pretend|--build GROUP=toolchain|base|graphics|multimedia|desktop'; \
		exit 2; }
	@bash build/build-packages.sh "$(MODE)" "$(GROUP)"

stage4:
	@test -n "$(COMMIT)" || { \
		echo 'Uso: make stage4 COMMIT=<sha1-do-projeto>  (ver build/build-stage4.sh)'; \
		exit 2; }
	@bash build/build-stage4.sh "$(COMMIT)"

release: preflight
	@echo 'Release: executar stage4 + media na Builder, apos preflight OK.'
	@echo 'O Makefile nao automatiza rebuilds de ISOs nem binpkgs.'
