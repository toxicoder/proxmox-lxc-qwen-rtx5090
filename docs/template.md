# Creating a Reusable Template

After the container is fully working:

1. Stop it: `pct stop <CTID>`
2. Convert to template: `pct template <CTID>`
3. Clone as needed: `pct clone <CTID> <NEW_CTID> --full`

Device passthrough entries are stored in the CT config and are preserved on clone.

You can also snapshot the working container before converting to a template if you want a rollback point.

## Notes

- Keep the host driver and the template’s userspace in sync. If you update the host driver, rebuild or update the template’s userspace.
- For production, pin the exact driver version in the scripts and in any automated rebuilds.
