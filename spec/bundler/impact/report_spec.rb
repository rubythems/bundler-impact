# frozen_string_literal: true

RSpec.describe Bundler::Impact::Report do
  def result(name, verdict: nil, calls: 0, uncertainties: [], error: nil)
    upgrade = Bundler::Impact::Upgrade.new(name: name, before: "1.0", after: "1.1")
    report = verdict && {
      "verdict" => verdict,
      "uncertainties" => uncertainties,
      "affected_calls" => Array.new(calls) do |index|
        {
          "call" => {"file" => "app.rb", "line" => index + 1},
          "change" => {"symbol_id" => "A#b", "kind" => "body_changed"},
          "matched_by" => "direct"
        }
      end
    }
    described_class::Result.new(upgrade: upgrade, report: report, error: error)
  end

  let(:mixed) do
    [
      found("quiet", "SAFE", "SAFE", finding("ruled_out", "No dynamic dispatch")),
      found("murky", "SAFE", "UNKNOWN", finding("unchecked", "load-time code of Murky changed (murky.rb)")),
      found("loud", "BEHAVIORAL", "UNKNOWN", finding("changed", "A#b: body_changed", 5), *Array.new(7) { |index| finding("unchecked", "reason #{index}") }),
      found("broken", "BREAKING", "BREAKING", finding("breaks", "A#gone: removed", 2), finding("changed", "A#b: body_changed", 1)),
      result("gone", error: "git source is not supported")
    ]
  end

  it "is SAFE with exit status 0 when there is nothing to analyze" do
    report = described_class.new([])

    expect([report.verdict, report.exit_status, report.to_s]).to eq(["SAFE", 0, "No gem upgrades to analyze.\n"])
  end

  it "takes the worst verdict and counts a failed analysis as UNKNOWN" do
    expect(described_class.new([result("a", verdict: "SAFE"), result("b", verdict: "BREAKING")]).exit_status).to eq(2)
    expect(described_class.new([result("a", verdict: "BREAKING"), result("b", error: "could not fetch")]).verdict).to eq("UNKNOWN")
  end

  def finding(level, message, sites = 0)
    {"level" => level, "message" => message, "sites" => Array.new(sites) { |index| {"file" => "app.rb", "line" => index + 1} }}
  end

  def found(name, verdict, strict, *findings)
    upgrade = Bundler::Impact::Upgrade.new(name: name, before: "1.0", after: "1.1")
    report = {"verdict" => verdict, "strict_verdict" => strict, "findings" => findings}
    described_class::Result.new(upgrade: upgrade, report: report, error: nil)
  end

  it "lists what breaks, what changed and what could not be checked, most urgent first" do
    expect(described_class.new(mixed).to_s).to eq(<<~TEXT)
      gem     upgrade     breaks  changed  unchecked  result
      broken  1.0 -> 1.1  1       1        0          🛑 BREAKS
      gone    1.0 -> 1.1  0       0        1          ❓ COULD NOT COMPARE
      loud    1.0 -> 1.1  0       1        7          ⚠️ BEHAVIOR CHANGED, ❓ 7 not checked
      murky   1.0 -> 1.1  0       0        1          ✅ NO CHANGES FOUND, ❓ 1 not checked
      quiet   1.0 -> 1.1  0       0        0          ✅ NO CHANGES FOUND

      broken 1.0 -> 1.1
        🛑 BREAKS (1)
          A#gone: removed (app.rb:1, app.rb:2)
        ⚠️ BEHAVIOR CHANGED (1)
          A#b: body_changed (app.rb:1)

      gone 1.0 -> 1.1
        ❓ COULD NOT CHECK (1)
          git source is not supported

      loud 1.0 -> 1.1
        ⚠️ BEHAVIOR CHANGED (1)
          A#b: body_changed (app.rb:1, app.rb:2, app.rb:3, 2 more)
        ❓ COULD NOT CHECK (7)
          reason 0
          reason 1
          reason 2
          reason 3
          reason 4
          ... 2 more; use --json for all

      murky 1.0 -> 1.1
        ❓ COULD NOT CHECK (1)
          load-time code of Murky changed (murky.rb)

      Overall: UNKNOWN
      Unchecked items never decide the result; pass --strict to exit 3 when there are any.
      Checks calls from this project into each gem. Calls between gems are not analyzed.
    TEXT
  end

  it "lets unchecked items decide the result only when strict" do
    gems = mixed.first(3)

    expect(described_class.new(gems).then { |report| [report.verdict, report.strict_verdict, report.exit_status] })
      .to eq(["BEHAVIORAL", "UNKNOWN", 1])
    strict = described_class.new(gems, strict: true)
    expect([strict.verdict, strict.exit_status]).to eq(["UNKNOWN", 3])
    expect(strict.to_s).not_to include("pass --strict")
  end

  it "reads the report of a smorg that has no findings" do
    unsure = result("unsure", verdict: "UNKNOWN", calls: 2, uncertainties: ["load-time code of Odd changed (odd.rb)"])
    blind = result("blind", verdict: "UNKNOWN", uncertainties: ["before: no supported files"])
    gone = result("gone", verdict: "BREAKING", calls: 1)
    gone.report["affected_calls"].first["change"]["kind"] = "removed"

    expect([unsure, blind, gone].map { |item| [item.verdict, item.strict_verdict] })
      .to eq([%w[BEHAVIORAL UNKNOWN], %w[UNKNOWN UNKNOWN], %w[BREAKING BREAKING]])
    expect(unsure.findings).to eq(
      [
        {"level" => "changed", "message" => "A#b: body_changed", "sites" => [{"file" => "app.rb", "line" => 1}, {"file" => "app.rb", "line" => 2}]},
        {"level" => "unchecked", "message" => "load-time code of Odd changed (odd.rb)", "sites" => []}
      ]
    )
    expect(gone.findings.map { |item| item["level"] }).to eq(["breaks"])
  end

  it "prints JSON with every report" do
    json = JSON.parse(described_class.new([result("a", verdict: "SAFE"), result("b", error: "nope")]).to_json)

    expect(json["verdict"]).to eq("UNKNOWN")
    expect(json["upgrades"].map { |upgrade| upgrade.values_at("name", "before", "after", "verdict", "error") })
      .to eq([["b", "1.0", "1.1", "UNKNOWN", "nope"], ["a", "1.0", "1.1", "SAFE", nil]])
    expect(json["upgrades"].last["report"]).to include("verdict" => "SAFE")
  end
end
