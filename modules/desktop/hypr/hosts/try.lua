-- try — the throwaway guest (modules/try-vm): one virtio-gpu output, no hardware cursor.
hl.monitor({ output = "", mode = "1920x1200", position = "0x0", scale = 1 })
hl.workspace_rule({ workspace = "1", persistent = true, default = true })

-- virtio-gpu has no hardware cursor plane; without this the pointer is invisible.
hl.config({ cursor = { no_hardware_cursors = true } })
