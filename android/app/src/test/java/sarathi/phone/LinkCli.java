package sarathi.phone;

import java.io.*;
import java.util.function.Supplier;

/** Runs the phone's account code and rules on a computer. rules FILE, or link FOLDER ADDRESS:PORT (new | join CODE:PORT). */
public class LinkCli {
    public static void main(String[] a) throws Exception {
        if (a[0].equals("rules")) {
            int ok = 0, all = 0; for (String l : java.nio.file.Files.readAllLines(new File(a[1]).toPath())) { String[] p = l.split(" => "); if (p.length < 2) continue; StringBuilder s = new StringBuilder(); for (String x : Rules.parts(p[0])) { Rules.Act r = Rules.parse(x); s.append(s.length() > 0 ? " ; " : "").append(r == null ? "none" : r.key()); } all++; if (s.toString().equals(p[1])) ok++; else System.out.println("MISS " + p[0] + "\n  want " + p[1] + "\n  got  " + s); }
            System.out.println(ok + "/" + all + " right"); System.exit(ok == all ? 0 : 1);
        }
        if (a[0].equals("jobs")) {
            int ok = 0, all = 0; java.util.List<Jobs.Thing> list = java.util.Arrays.asList(new Jobs.Thing("button", "Search"), new Jobs.Thing("field", "Message"), new Jobs.Thing("button", "Send"), new Jobs.Thing("switch", "Dark mode"));
            for (String l : java.nio.file.Files.readAllLines(new File(a[1]).toPath())) {
                String[] p = l.split(" => "); if (p.length < 2 || l.startsWith("#")) continue; String g, x = p[0].length() > 3 ? p[0].substring(3) : "";
                if (p[0].startsWith("m: ")) { Jobs.Move m = Jobs.move(x, list, "tell 98765 43210 I'm late"); g = m == null ? "none" : m.toString(); } else if (p[0].startsWith("r: ")) g = Jobs.risky(x, "") ? "asks" : "goes ahead"; else if (p[0].startsWith("b: ")) g = Jobs.blocked(x.split(" ", 2)[0], x.split(" ", 2)[1], false) == null ? "fine" : "stays out"; else { String[] w = Jobs.wants(p[0]); g = w == null ? "none" : w[0] + "|" + w[1]; }
                all++; if (g.equals(p[1])) ok++; else System.out.println("MISS " + p[0] + "\n     want " + p[1] + "\n     got  " + g);
            } System.out.println(ok + "/" + all + " right"); System.exit(ok == all ? 0 : 1);
        }
        if (a[0].equals("know")) {
            int ok = 0, all = 0; for (String l : java.nio.file.Files.readAllLines(new File(a[1]).toPath())) {
                String[] p = l.split(" => "); if (p.length < 2 || l.startsWith("#")) continue; String g; if (p[0].startsWith("f: ")) g = Know.fact(p[0].substring(3)) ? "yes" : "no"; else if (p[0].startsWith("r: ")) { g = Know.recall(p[0].substring(3), java.util.Arrays.asList("I parked on level 3", "my locker number is 214", "Priya likes mango")); if (g == null) g = "none"; }
                else { String[] k = Know.parse(p[0]); g = k == null ? "none" : k[0] + (k[1].isEmpty() ? "" : "|" + k[1]); } all++; if (g.equals(p[1])) ok++; else System.out.println("MISS " + p[0] + "\n     want " + p[1] + "\n     got  " + g);
            } System.out.println(ok + "/" + all + " right"); System.exit(ok == all ? 0 : 1);
        }
        if (a[0].equals("ask")) { System.out.println(a[1].startsWith("? ") ? Know.lookup(a[1].substring(2)) : Know.answer(a[1], new Know.Store() { public String get(String k) { return k.equals("city") ? "Kochi" : ""; } public void put(String k, String v) { } }, "IN")); System.exit(0); }
        if (a[0].equals("where")) {
            java.util.List<Member> ds = new java.util.ArrayList<>(); for (String x : new String[]{"m MacBook mac", "d Dell windows", "p M31 android"}) { String[] p = x.split(" "); Member d = new Member(); d.id = p[0]; d.name = p[1]; d.kind = p[2]; d.added = 1; ds.add(d); } int ok = 0, all = 0;
            for (String l : java.nio.file.Files.readAllLines(new File(a[1]).toPath())) { String[] p = l.split(" => "); if (p.length < 2) continue; Where.last = ""; Where.Job j = null; for (String x : p[0].split(" >> ")) j = Where.said(x, ds, "m"); String g = j == null ? "none" : j.kind.equals("send") ? "send " + (j.a == null ? "-" : j.a) + " " + j.b + " " + j.text : j.kind.equals("here") ? "here " + j.text : (j.kind + " " + (j.a == null ? "" : j.a) + " " + j.text).replace("  ", " ").trim(); all++; if (g.equalsIgnoreCase(p[1])) ok++; else System.out.println("MISS " + p[0] + "\n  want " + p[1] + "\n  got  " + g); }
            System.out.println(ok + "/" + all + " right"); System.exit(ok == all ? 0 : 1);
        }
        Link l = new Link(); l.folder = new File(a[1]); l.address = a[2].split(":")[0]; l.at = Integer.parseInt(a[2].split(":")[1]); File pic = new File(a[1], "Phone screen.png"); l.folder.mkdirs();
        l.host = new Link.Host() {
            public Link.Reply handle(String t, boolean sure) { return t.startsWith("call") && !sure ? new Link.Reply("Call " + t.substring(5) + "?", true) : new Link.Reply("Phone did: " + t, false); } public void arrived(File f, String n, Member d, boolean show) { File to = new File(a[1], n); f.renameTo(to); System.out.println("FILE " + n + " " + to.length() + " from " + d.name + " " + show); }
            public void say(String s) { System.out.println("SAID " + s); } public void changed() { } public String clip() { return "copied on the phone"; } public void setClip(String s) { System.out.println("CLIP " + s); } public File picture() throws IOException { try (FileOutputStream f = new FileOutputStream(pic)) { f.write(new byte[700000]); } return pic; } public File find(String w) { try { return w.contains("essay") ? picture() : null; } catch (IOException e) { return null; } } public void ring() { System.out.println("RING"); } public boolean locked() { return false; } };
        l.load(); if (a[3].equals("new")) l.create("Test", "M31"); else if (a[3].equals("join")) { String[] c = a[4].split(":"); l.joinPort = Integer.parseInt(c[1]); String r = l.join(c[0], "M31"); System.out.println("JOIN " + (r == null ? "ok" : r)); } else l.start();
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in)); for (String s; (s = in.readLine()) != null; ) {
            if (s.equals("invite")) { l.invite(); System.out.println("CODE " + l.code); } else if (s.startsWith("wait ")) Thread.sleep(Integer.parseInt(s.substring(5)) * 1000L);
            else { Where.Job j = Where.parse(s, l.here(), l.me); if (j == null) { System.out.println(s + " -> not for another device"); continue; } @SuppressWarnings("unchecked") Supplier<String>[] sure = new Supplier[1]; System.out.println(s + " -> " + l.far(j, l.host, sure)); if (sure[0] != null) System.out.println("  yes -> " + sure[0].get()); } } System.exit(0);
    }
}
