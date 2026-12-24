// 「見つかった項目」の測定（fields モード・docs/field-selection-design.md）。make_fields.py の架空の書類を文字認識に通し、
// 書いた項目ごとに「正しい種類で見つかったか・覆えているか」と、余計に拾ったものを数える。
//   VM: dotnet run -c Release -- fields <dir>
using System.IO;
using System.Text.Json;
using Fuseo.Core.Analysis;
using Fuseo.Core.Geometry;
using Fuseo.Input;
using Fuseo.Input.Ocr;

static class FieldsMode
{
    private static double Coverage(NormRect t, NormRect by)
    {
        var w = Math.Min(t.Right, by.Right) - Math.Max(t.X, by.X);
        var h = Math.Min(t.Bottom, by.Bottom) - Math.Max(t.Y, by.Y);
        return w <= 0 || h <= 0 ? 0 : w * h / (t.W * t.H);
    }

    /// <summary>文字の四角形（傾きあり）の中に打った点のうち、塗る範囲に入る割合。</summary>
    private static double Covered(double[][] poly, IEnumerable<NormRect> masks)
    {
        var m = masks.ToList(); int inside = 0, n = 0;
        for (var i = 0; i <= 40; i++)
            foreach (var v in (double[])[0.25, 0.5, 0.75])
            {
                var u = 0.01 + 0.98 * i / 40;
                double At(int k) => (poly[0][k] * (1 - u) + poly[1][k] * u) * (1 - v) + (poly[3][k] * (1 - u) + poly[2][k] * u) * v;
                var (x, y) = (At(0), At(1)); n++;
                if (m.Any(r => x >= r.X - 0.005 && x <= r.Right + 0.005 && y >= r.Y - 0.005 && y <= r.Bottom + 0.005)) inside++;
            }
        return (double)inside / n;
    }

    public static async Task<int> RunAsync(string dir)
    {
        var recognizer = WindowsOcrRecognizer.TryCreate();
        if (recognizer is null) { Console.WriteLine("日本語の文字認識が無い"); return 1; }
        var total = new SortedDictionary<string, (int ok, int other, int n)>();
        var byCondition = new SortedDictionary<string, (int ok, int n)>();
        var extras = 0;
        foreach (var file in JsonDocument.Parse(File.ReadAllText(Path.Combine(dir, "fields-expected.json"))).RootElement.EnumerateObject())
        {
            var page = (await new PageSource().LoadAsync([Path.Combine(dir, file.Name)], _ => Task.FromResult<string?>(null), default))[0].Bitmap;
            var ocr = await recognizer.RecognizeAsync(page, default);
            var found = TextFieldFinder.Find(ocr, (double)page.Width / page.Height);
            var used = new HashSet<FoundField>();
            var misses = new List<string>();
            foreach (var t in file.Value.GetProperty("fields").EnumerateArray())
            {
                var kind = t.GetProperty("kind").GetString()!;
                var b = t.GetProperty("box").EnumerateArray().Select(v => v.GetDouble()).ToArray();
                var box = new NormRect(b[0], b[1], b[2], b[3]);
                var poly = t.GetProperty("poly").EnumerateArray().Select(q => q.EnumerateArray().Select(v => v.GetDouble()).ToArray()).ToArray();
                var hits = found.Where(f => Coverage(box, f.Box) > 0.1).ToList();
                foreach (var h in hits) used.Add(h);
                // 1 つの値が 2 つに割れることもあるので、同じ種類の覆いを足す
                var right = hits.Where(f => f.Kind.ToString().Equals(kind, StringComparison.OrdinalIgnoreCase)).Select(f => f.Box) is var same ? Covered(poly, same) : 0;
                var ok = right >= 0.97; var other = !ok && Covered(poly, hits.Select(f => f.Box)) >= 0.97;
                var c = total.GetValueOrDefault(kind); total[kind] = (c.ok + (ok ? 1 : 0), c.other + (other ? 1 : 0), c.n + 1);
                var cond = file.Value.GetProperty("condition").GetString()!;
                var k = byCondition.GetValueOrDefault(cond); byCondition[cond] = (k.ok + (ok ? 1 : 0), k.n + 1);
                if (!ok)
                    misses.Add($"  {(other ? "種類違い" : "なし")} {kind} 「{t.GetProperty("text").GetString()}」 cov={right:F2} OCR=" + string.Join(" / ",
                        ocr.Where(o => Coverage(box, o.Box) > 0.1).Select(o => $"[{o.Text}]")));
            }
            var extra = found.Where(f => !used.Contains(f)).ToList(); extras += extra.Count;
            Console.WriteLine($"{file.Name}: 行 {ocr.Count} 見つかった {found.Count} 余計 {extra.Count}");
            foreach (var m in misses) Console.WriteLine(m);
            foreach (var x in extra)
                Console.WriteLine($"  余計 {x.Kind} OCR=" + string.Join(" / ", ocr.Where(o => Coverage(x.Box, o.Box) > 0.1).Select(o => $"[{o.Text}]")));
        }
        foreach (var (k, v) in total) Console.WriteLine($"SUM {k,-11} {v.ok}/{v.n} 種類違い {v.other}");
        foreach (var (k, v) in byCondition) Console.WriteLine($"SUM {k,-11} {v.ok}/{v.n}");
        Console.WriteLine($"SUM 余計 {extras}");
        return 0;
    }
}
