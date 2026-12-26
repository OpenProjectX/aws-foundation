.PHONY: check
check:
	tofu fmt -check -recursive
	tofu init -backend=false -input=false
	tofu validate
	tofu test
	bash -n live/check.sh
	bash -n live/validate-policies.sh
	bash -n member/change.sh
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-live" tofu -chdir=live init -backend=false -lockfile=readonly
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-live" tofu -chdir=live validate
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-member" tofu -chdir=member init -backend=false -lockfile=readonly
	TF_DATA_DIR="$(CURDIR)/.terraform/ci-member" tofu -chdir=member test
