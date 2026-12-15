-- A group invite while listed: Blizzard's popup with the group under it.
A.open(); S.results(); S.tick(5)
A.frame():Hide()
S.partyInvite("Thrallgar", false, false, true)
S.tick(0.1)
