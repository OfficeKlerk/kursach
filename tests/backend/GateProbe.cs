using Xunit;
public class GateProbe
{
    [Fact]
    public void ExpectedFailure() => Assert.Fail("SB-21 deliberate gate probe");
}
