package sarathi.phone;

import java.text.DecimalFormat;
import java.text.DecimalFormatSymbols;
import java.util.*;
import java.util.regex.*;

/** Sums and unit changes, worked out exactly. Never guessed by an AI. The same rules as the Mac and Windows. */
class Sums {
    private static final Map<String, double[]> UNITS = new HashMap<>(); private static final Map<String, String> NAMES = new HashMap<>();
    static {
        for (String s : "mm 1 .001,cm 1 .01,m 1 1,km 1 1000,in 1 .0254,ft 1 .3048,mi 1 1609.344,g 2 1,kg 2 1000,lb 2 453.59237,oz 2 28.349523125,ml 3 1,l 3 1000,kmh 4 1,mph 4 1.609344".split(",")) { String[] p = s.split(" "); UNITS.put(p[0], new double[]{Double.parseDouble(p[1]), Double.parseDouble(p[2])}); }
        for (String s : "in inch inches,ft foot feet,mi mile miles,m metre meter metres meters,km kilometre kilometer kilometres kilometers kms,cm centimetre centimeter centimetres centimeters,kg kilo kilos kgs kilogram kilograms,g gram grams,lb pound pounds lbs,oz ounce ounces,l litre liter litres liters,ml millilitres milliliters,c celsius,f fahrenheit,kmh km/h kph".split(",")) { String[] p = s.split(" "); for (String n : p) NAMES.put(n, p[0]); }
    }
    private static String show(double d) { return new DecimalFormat("#,##0.######", new DecimalFormatSymbols(Locale.US)).format(d); }
    private static String unit(String s) { String n = NAMES.get(s); return n == null ? s : n; }

    /** The answer, or null when it isn't a sum. Takes lower-case text. */
    static String result(String raw) {
        String e = raw.replaceFirst("^(?:what(?:'s| is|s)|calculate|work out|how much is|compute|convert|solve)\\s+", "").replaceAll("^[?= ]+|[?= ]+$", "");
        Matcher q = Pattern.compile("how many ([a-z]+) (?:are |is )?(?:there )?in (?:an? )?(\\d+(?:\\.\\d+)?)? ?([a-z]+)").matcher(e);
        if (q.matches()) e = (q.group(2) == null ? "1" : q.group(2)) + " " + q.group(3) + " in " + q.group(1);
        Matcher u = Pattern.compile("(-?\\d+(?:\\.\\d+)?) ?(?:degrees? )?([a-z/]+) (?:in|to|into) (?:degrees? )?([a-z/]+)").matcher(e);
        if (u.matches()) {
            double v = Double.parseDouble(u.group(1)); String a = unit(u.group(2)), b = unit(u.group(3));
            if (a.equals("c") && b.equals("f")) return show(v * 9 / 5 + 32) + " °F"; if (a.equals("f") && b.equals("c")) return show((v - 32) * 5 / 9) + " °C";
            double[] x = UNITS.get(a), y = UNITS.get(b); if (x != null && y != null && x[0] == y[0]) return show(v * x[1] / y[1]) + " " + b;
        }
        if (e.length() > 200 || e.matches("\\d{1,2}[-/]\\d{1,2}[-/]\\d{2,4}")) return null;
        String[][] swaps = {{"(\\d),(?=\\d{3}\\b)", "$1"}, {"(\\d+(?:\\.\\d+)?) ?(?:%|percent) of ", "($1/100)*"}, {"\\bsquare root of (\\d+(?:\\.\\d+)?)", "($1)^0.5"}, {"\\b(?:plus|and)\\b", "+"}, {"\\bminus\\b", "-"}, {"\\b(?:times|multiplied by|into|x)\\b|(?<=\\d)x(?=\\d)|×", "*"}, {"\\b(?:divided by|over)\\b|÷", "/"}, {"\\bsquared\\b", "^2"}, {"\\bcubed\\b", "^3"}, {"to the power of", "^"}, {" ", ""}};
        for (String[] s : swaps) e = e.replaceAll(s[0], s[1]);
        if (!e.matches("[\\d.+\\-*/^()]+") || !e.matches(".*\\d.*[+\\-*/^].*\\d.*")) return null;
        try { Sums p = new Sums(e); double v = p.add(); return p.i == e.length() && !Double.isNaN(v) && !Double.isInfinite(v) ? show(v) : null; } catch (NumberFormatException x) { return null; }
    }
    private final String s; private int i; private Sums(String s) { this.s = s; }
    private boolean at(String c) { return i < s.length() && c.indexOf(s.charAt(i)) >= 0; }
    private double add() { double v = mul(); while (at("+-")) { char o = s.charAt(i++); double r = mul(); v = o == '+' ? v + r : v - r; } return v; }
    private double mul() { double v = neg(); while (at("*/")) { char o = s.charAt(i++); double r = neg(); v = o == '*' ? v * r : v / r; } return v; }
    private double neg() { if (at("-")) { i++; return -neg(); } double v = atom(); if (at("^")) { i++; return Math.pow(v, neg()); } return v; }
    private double atom() { if (at("(")) { i++; double v = add(); if (!at(")")) throw new NumberFormatException(); i++; return v; } int a = i; while (at("0123456789.")) i++; return Double.parseDouble(s.substring(a, i)); }
}
