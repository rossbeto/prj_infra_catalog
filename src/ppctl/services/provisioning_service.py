"""The self-service flow: validate -> render -> plan -> apply the saved plan -> record."""

from collections.abc import Mapping
from dataclasses import dataclass

from ppctl.domain.directory import Environment
from ppctl.domain.errors import GuardRefused, PolicyDenied
from ppctl.domain.inventory import Instance
from ppctl.domain.plan import PlanResult
from ppctl.domain.policy import GateDecision, gate
from ppctl.domain.request import ProductRequest
from ppctl.ports import Clock, Inventory, PolicyEngine, Terraform, Workspace
from ppctl.services.request_service import PreparedRequest, RequestService


@dataclass(frozen=True)
class PlanOutcome:
    prepared: PreparedRequest
    plan: PlanResult
    decision: GateDecision


@dataclass(frozen=True)
class ApplyOutcome:
    planned: PlanOutcome
    outputs: Mapping[str, object]


class ProvisioningService:
    def __init__(
        self,
        requests: RequestService,
        workspace: Workspace,
        terraform: Terraform,
        policy: PolicyEngine,
        inventory: Inventory,
        clock: Clock,
        *,
        allow_real_aws: bool = False,
    ) -> None:
        self._requests = requests
        self._workspace = workspace
        self._terraform = terraform
        self._policy = policy
        self._inventory = inventory
        self._clock = clock
        self._allow_real_aws = allow_real_aws

    def plan(self, request: ProductRequest) -> PlanOutcome:
        prepared = self._requests.prepare(request)
        self._guard_target(prepared.stack.environment, applying=False)
        return self._plan(prepared, destroy=False)

    def apply(self, request: ProductRequest) -> ApplyOutcome:
        prepared = self._requests.prepare(request)
        self._guard_target(prepared.stack.environment, applying=True)
        planned = self._plan(prepared, destroy=False)
        self._require_allowed(planned.decision)
        outputs = self._terraform.apply(planned.plan)  # exactly the plan the gate checked
        stack = prepared.stack
        self._inventory.record(
            Instance(
                key=stack.key,
                product=stack.product.name,
                version=str(stack.product.version),
                applied_at=self._clock.now(),
                outputs=outputs,
            )
        )
        return ApplyOutcome(planned=planned, outputs=outputs)

    def destroy(self, request: ProductRequest) -> PlanOutcome:
        prepared = self._requests.prepare(request)
        environment = prepared.stack.environment
        if environment.protected:
            raise GuardRefused(f"environment '{environment.name}' is protected: ppctl never destroys there")
        self._guard_target(environment, applying=True)
        planned = self._plan(prepared, destroy=True)
        self._require_allowed(planned.decision)
        self._terraform.apply(planned.plan)
        self._inventory.remove(prepared.stack.key)
        return planned

    def _plan(self, prepared: PreparedRequest, *, destroy: bool) -> PlanOutcome:
        stack_dir = self._workspace.write(prepared.stack)
        plan = self._terraform.plan(stack_dir, destroy=destroy)
        findings = self._policy.evaluate(plan.json_file, self._clock.now().date())
        return PlanOutcome(prepared=prepared, plan=plan, decision=gate(findings))

    def _guard_target(self, environment: Environment, *, applying: bool) -> None:
        if environment.target != "aws":
            return
        if not self._allow_real_aws:
            raise GuardRefused(f"'{environment.name}' targets real AWS: set PPCTL_ALLOW_REAL_AWS=yes to plan")
        if applying:
            raise GuardRefused("changing real AWS is not part of the simple demo: plan only")

    @staticmethod
    def _require_allowed(decision: GateDecision) -> None:
        if not decision.allowed:
            raise PolicyDenied([finding.message for finding in decision.denies])
