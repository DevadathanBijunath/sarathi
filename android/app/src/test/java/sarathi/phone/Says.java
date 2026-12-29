package sarathi.phone;
public class Says { static int bad; static void is(String n, boolean b) { System.out.println((b ? "ok   " : "FAIL ") + n); if (!b) bad++; }
 public static void main(String[] a) {
  is("maths", Rules.plain("It is $2\\text{H}_2 + \\text{O}_2 \\rightarrow 2\\text{H}_2\\text{O}$.").equals("It is 2H₂ + O₂ → 2H₂O.")); is("times", Rules.plain("$7 \\times 13 = 91$").equals("7 × 13 = 91")); is("price", Rules.plain("It costs $5, not $6.").equals("It costs $5, not $6."));
  is("sentence", "Plants make food. They use".substring(0, Rules.sentence("Plants make food. They use", 0)).equals("Plants make food.")); is("half sentence", Rules.sentence("It is 3.5 metres", 0) == 0);
  for (String s : new String[]{"who won yesterday's match", "latest news", "weather in Kochi", "what is the price of gold today"}) is("look up: " + s, Rules.fresh(s)); for (String s : new String[]{"what is photosynthesis", "who wrote Chemmeen", "what is 15% of 840", "how do I revise for a test"}) is("own: " + s, !Rules.fresh(s)); System.exit(bad); } }
