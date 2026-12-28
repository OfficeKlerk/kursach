import Testing
import ContractSmoke

@Test func generatedOperation() {
    #expect(Operations.listModes.id == "listModes")
}

@Test func reviewedOperations() {
    #expect(Operations.readyLegacy.id == "readyLegacy")
    #expect(Operations.externalLogin.id == "externalLogin")
    #expect(Operations.editAchievement.id == "editAchievement")
    #expect(Operations.removeAchievement.id == "removeAchievement")
    #expect(Operations.deleteMe.id == "deleteMe")
    #expect(Operations.uploadFile.id == "uploadFile")
}
