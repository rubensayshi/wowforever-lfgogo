-- Check location on a group: the leader's /who came back, the rest wait.
-- (LFGogo only; other addons show the plain list.)
A.open(); S.results(); S.tick(5)
if A.checkLocation then
	A.checkLocation("Ironbeard")
	S.tick(1)
	A.hoverRow("Ironbeard")
end
