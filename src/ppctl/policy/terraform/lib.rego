# Helpers over the Terraform plan JSON.
package main

# Managed resources that exist after this change (created, updated, replaced or unchanged).
present contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	rc.change.actions != ["delete"]
}

# Managed resources this plan creates or updates (incl. the create half of a replace).
changing contains rc if {
	some rc in present
	some action in rc.change.actions
	action in {"create", "update"}
}

# Managed resources this plan deletes (a delete, or the delete half of a replace).
deleting contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	"delete" in rc.change.actions
}

# The module instance a resource belongs to ("" for root-level resources).
module_of(rc) := object.get(rc, "module_address", "")

# The first module call on the path, e.g. "module.invoices.module.labels" -> "invoices"; undefined at the root.
top_module_call(rc) := name if {
	parts := regex.find_all_string_submatch_n(`^module\.([^.\[]+)`, module_of(rc), 1)
	count(parts) == 1
	name := parts[0][1]
}
