.PHONY: check
check:
	tofu fmt -check -recursive
	tofu init -backend=false -input=false
	tofu validate
	tofu test
