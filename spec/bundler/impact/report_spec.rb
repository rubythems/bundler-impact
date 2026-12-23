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

  it "is SAFE with exit status 0 when there is nothing to analyze" do
    report = described_class.new([])

    expect([report.verdict, report.exit_status, report.to_s]).to eq(["SAFE", 0, "No gem upgrades to analyze.\n"])
  end

  it "takes the worst verdict and counts a failed analysis as UNKNOWN" do
    expect(described_class.new([result("a", verdict: "SAFE"), result("b", verdict: "BREAKING")]).exit_status).to eq(2)
    expect(described_class.new([result("a", verdict: "BREAKING"), result("b", error: "could not fetch")]).verdict).to eq("UNKNOWN")
  end

  it "prints a table, worst first, with calls and reasons" do
    report = described_class.new(
      [
        result("quiet", verdict: "SAFE"),
        result("loud", verdict: "BEHAVIORAL", calls: 7),
        result("odd", verdict: "UNKNOWN", uncertainties: ["load-time code of Odd changed (odd.rb)"]),
        result("gone", error: "git source is not supported")
      ]
    )

    expect(report.to_s).to eq(<<~TEXT)
      gem    upgrade     verdict     calls  unknowns
      gone   1.0 -> 1.1  UNKNOWN     0      1
      odd    1.0 -> 1.1  UNKNOWN     0      1
      loud   1.0 -> 1.1  BEHAVIORAL  7      0
      quiet  1.0 -> 1.1  SAFE        0      0

      gone: git source is not supported

      odd:
        unknown: load-time code of Odd changed (odd.rb)

      loud:
        app.rb:1 A#b (body_changed, direct)
        app.rb:2 A#b (body_changed, direct)
        app.rb:3 A#b (body_changed, direct)
        app.rb:4 A#b (body_changed, direct)
        app.rb:5 A#b (body_changed, direct)
        ... 2 more; use --json for all

      Overall: UNKNOWN
      Checks calls from this project into each gem. Calls between gems are not analyzed.
    TEXT
  end

  it "prints JSON with every report" do
    json = JSON.parse(described_class.new([result("a", verdict: "SAFE"), result("b", error: "nope")]).to_json)

    expect(json["verdict"]).to eq("UNKNOWN")
    expect(json["upgrades"].map { |upgrade| upgrade.values_at("name", "before", "after", "verdict", "error") })
      .to eq([["b", "1.0", "1.1", "UNKNOWN", "nope"], ["a", "1.0", "1.1", "SAFE", nil]])
    expect(json["upgrades"].last["report"]).to include("verdict" => "SAFE")
  end
end
