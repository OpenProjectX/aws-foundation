.PHONY: check
check:
	tofu fmt -check -recursive
	tofu init -backend=false -input=false
	tofu validate
	tofu test
	bash -n accounts/run.sh
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-accounts" tofu -chdir=accounts init -backend=false -lockfile=readonly
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-accounts" tofu -chdir=accounts validate
