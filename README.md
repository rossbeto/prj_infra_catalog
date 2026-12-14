# AWS platform products

Standard AWS services packaged as **opinionated, self-service products**. An app team
asks for a resource with a 10-line request file; `ppctl` validates it against the product catalog, plans it with
Terraform, runs a policy-as-code gate and applies it. The result is encrypted, tagged and private by default.

The main idea is that the all the team enjoys a standard set of product with a customized setup that is enforced by an organization.

## Quickstart

Requirements: Docker, [uv](https://docs.astral.sh/uv/), Terraform 1.17, the AWS CLI.

```bash
make setup          # Python environment from uv.lock
make lint           # ruff, mypy --strict, import-linter layer contracts, terraform validate, tflint
make test           # pytest, terraform test (mocked AWS provider)
make emu-up         # Floci on 127.0.0.1:16566

uv run ppctl catalog list
uv run ppctl apply requests/payments/invoices-bucket.yaml          # validate, plan, policy gate, apply
uv run ppctl inventory
make emu-down
```

## License

MIT