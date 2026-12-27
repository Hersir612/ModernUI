local ok, realRefreshLeaderCache, realIsMemberLeader, realIsMemberHelper, realIsUnitLeader = ...

-- Client 18.0: a UniqueId is an int64. The leader cache compares numbers; a userdata method
-- such as uid.IsEqual would index a number and throw.
do
	local savedRaid, savedGroup = raid, group
	raid = {
		IsExist = function() return true end,
		GetLeader = function() return 9000000002 end,
		GetLeaderHelpers = function() return { 9000000003 } end,
		GetMembers = function() return { { { id = 501, uniqueId = 9000000001, className = "MAGE" },
			{ id = 502, uniqueId = 9000000002, className = "PRIEST" },
			{ id = 503, uniqueId = 9000000003, className = "WARRIOR" } } } end,
	}
	group = { GetMembers = function() return nil end, GetLeader = function() return nil end }
	realRefreshLeaderCache()
	ok(realIsUnitLeader(502) and not realIsUnitLeader(501), "uniqueId (number): the raid leader's ObjectId is found")
	ok(realIsMemberLeader({ uniqueId = 9000000002, className = "PRIEST" })
		and not realIsMemberLeader({ uniqueId = 9000000001, className = "MAGE" }),
		"uniqueId (number): the leader is told by ==")
	ok(realIsMemberHelper({ uniqueId = 9000000003, className = "WARRIOR" })
		and not realIsMemberHelper({ uniqueId = 9000000001, className = "MAGE" }),
		"uniqueId (number): an assistant is told by ==")
	raid, group = savedRaid, savedGroup
	realRefreshLeaderCache()
end

-- The buff caster helper (client 18.0): casterId first, GetBuffProducer only when it is missing.
do
	local savedProducer, asked = object.GetBuffProducer, 0
	object.GetBuffProducer = function(id) asked = asked + 1; return id == 9 and { casterId = 42 } or nil end
	ok(E.Formatting.BuffCasterId({ casterId = 7 }, 9) == 7 and asked == 0, "buffCasterId: casterId wins, nothing else asked")
	ok(E.Formatting.BuffCasterId({}, 9) == 42 and asked == 1, "buffCasterId: a missing casterId asks GetBuffProducer")
	ok(E.Formatting.BuffCasterId({}, nil) == nil and asked == 1, "buffCasterId: no instance id, no question")
	object.GetBuffProducer = savedProducer
end
ok(userMods.SendEvent == nil, "the userMods mock has no SendEvent (removed in client 18.0)")
