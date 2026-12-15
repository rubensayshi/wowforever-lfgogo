-- Role, class and text filters set.
A.open(); S.results()
A.setFilters({ roles = { DAMAGER = true }, classes = { MAGE = true, ROGUE = true, HUNTER = true }, text = "sm" })
S.tick(5)
