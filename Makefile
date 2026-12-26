EMACS ?= emacs

.PHONY: test
test:
	date -Is
	$(EMACS) -Q --batch -l package --eval "(package-initialize)" \
		-L . -L test -l skiff-tests \
		-f ert-run-tests-batch-and-exit
