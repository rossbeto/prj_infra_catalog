# Plan-time guardrails (masterplan §3.2, layer 3): input is `terraform show -json <planfile>`.
#
# Each rule file adds objects {rule, address, msg} to `violations`. This file turns them into `deny`
# messages, unless an active exception covers that rule and address (data.exceptions, see
# policy/data/exceptions.yaml). Expired exceptions no longer apply and produce a `warn`.
package main

# The date exceptions are compared with: data.policy_context.today (YYYY-MM-DD) when the caller provides it
# (ppctl passes its clock; tests pass a fixed date), otherwise the real date.
today := d if {
	d := data.policy_context.today
} else := time.format([time.now_ns(), "UTC", "2006-01-02"])

deny contains msg if {
	some v in violations
	not excepted(v.rule, v.address)
	msg := sprintf("%s %s: %s", [v.rule, v.address, v.msg])
}

warn contains msg if {
	some e in data.exceptions
	substring(e.expires, 0, 10) < today
	some rc in input.resource_changes
	glob.match(e.address, [], rc.address)
	msg := sprintf("%s exception for %s expired on %s (owner %s): the rule applies again", [e.rule, e.address, e.expires, e.owner])
}

excepted(rule, address) if {
	some e in data.exceptions
	e.rule == rule
	glob.match(e.address, [], address)
	substring(e.expires, 0, 10) >= today
}
