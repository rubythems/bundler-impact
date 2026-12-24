# frozen_string_literal: true

require "json"

module Bundler
  module Impact
    # The outcome for every upgrade, as a table or as JSON.
    class Report
      # `report` is smorg's impact report; `error` says why there is none.
      Result = Data.define(:upgrade, :report, :error) do
        def verdict
          # An upgrade that could not be analyzed is not known to be safe.
          return "UNKNOWN" unless report

          found = report.fetch("verdict")
          return found if report.key?("findings") || found != "UNKNOWN"
          # A smorg without findings says UNKNOWN for anything it could not
          # check. Only a report with nothing compared stays UNKNOWN.
          return found if report.fetch("parse_errors", []).any? || uncertainties.any? { |reason| reason.end_with?(NOTHING_TO_COMPARE) }

          affected_calls.empty? ? "SAFE" : "BEHAVIORAL"
        end

        # UNKNOWN whenever smorg could not check something.
        def strict_verdict
          report ? report.fetch("strict_verdict") { report.fetch("verdict") } : "UNKNOWN"
        end

        def affected_calls
          report ? report.fetch("affected_calls", []) : []
        end

        def uncertainties
          report ? report.fetch("uncertainties", []) : [error]
        end

        # smorg's findings, most urgent first. A smorg without them still
        # reports affected calls and uncertainties, which say the same.
        def findings
          return [finding("unchecked", error)] unless report

          report.fetch("findings") { legacy_findings }
        end

        # @param level [String] one of LEVELS
        def count(level)
          findings.count { |finding| finding["level"] == level }
        end

        def to_h
          {
            name: upgrade.name,
            before: upgrade.before,
            after: upgrade.after,
            verdict: verdict,
            strict_verdict: strict_verdict,
            error: error,
            report: report
          }
        end

        private

        def finding(level, message, sites = [])
          {"level" => level, "message" => message, "sites" => sites}
        end

        def legacy_findings
          calls = affected_calls.group_by { |hit| hit.fetch("change").values_at("symbol_id", "kind") }
          found = calls.map do |(id, kind), hits|
            sites = hits.map { |hit| hit.fetch("call").slice("file", "line") }
            finding(BREAKING_KINDS.include?(kind) ? "breaks" : "changed", "#{id}: #{kind}", sites)
          end
          found.concat(uncertainties.map { |reason| finding("unchecked", reason) })
          found.sort_by.with_index { |item, index| [LEVELS.index(item["level"]), index] }
        end
      end

      MAX_LINES = 5
      # How smorg ends the reason for a side it found no code in.
      NOTHING_TO_COMPARE = "no supported files"
      # Call sites shown after one finding.
      MAX_SITES = 3
      # smorg's finding levels, most urgent first.
      LEVELS = %w[breaks changed unchecked ruled_out].freeze
      BREAKING_KINDS = %w[removed signature_changed visibility_restricted].freeze
      SECTIONS = {
        "breaks" => "🛑 BREAKS",
        "changed" => "⚠️ BEHAVIOR CHANGED",
        "unchecked" => "❓ COULD NOT CHECK"
      }.freeze
      HEADLINES = {
        "BREAKING" => "🛑 BREAKS",
        "BEHAVIORAL" => "⚠️ BEHAVIOR CHANGED",
        "SAFE" => "✅ NO CHANGES FOUND",
        "UNKNOWN" => "❓ COULD NOT COMPARE"
      }.freeze
      # Most urgent first: what breaks, then what could not be compared at all.
      URGENCY = %w[BREAKING UNKNOWN BEHAVIORAL SAFE].freeze

      attr_reader :results

      # @param strict [Boolean] treat anything smorg could not check as UNKNOWN
      def initialize(results, strict: false, **)
        @strict = strict
        @results = results.sort_by do |result|
          [URGENCY.index(result.verdict), -result.count("unchecked"), result.upgrade.name]
        end
      end

      # The worst verdict; SAFE when there was nothing to upgrade.
      def verdict
        worst(results.map { |result| @strict ? result.strict_verdict : result.verdict })
      end

      # The worst verdict when anything unchecked counts as UNKNOWN.
      def strict_verdict
        worst(results.map(&:strict_verdict))
      end

      def exit_status
        VERDICTS.index(verdict)
      end

      def to_json(*)
        JSON.pretty_generate(verdict: verdict, strict_verdict: strict_verdict, upgrades: results.map(&:to_h))
      end

      def to_s
        return "No gem upgrades to analyze.\n" if results.empty?

        rows = results.map do |result|
          upgrade = result.upgrade
          [
            upgrade.name,
            "#{upgrade.before} -> #{upgrade.after}",
            *SECTIONS.keys.map { |level| result.count(level).to_s },
            headline(result)
          ]
        end
        lines = table([["gem", "upgrade", "breaks", "changed", "unchecked", "result"], *rows])
        results.each { |result| lines.concat(details(result)) }
        lines << ""
        lines << "Overall: #{verdict}"
        lines << "Unchecked items never decide the result; pass --strict to exit 3 when there are any." unless @strict
        lines << "Checks calls from this project into each gem. Calls between gems are not analyzed."
        "#{lines.join("\n")}\n"
      end

      private

      def table(rows)
        widths = rows.transpose.map { |column| column.map(&:size).max }
        rows.map { |row| row.zip(widths).map { |cell, width| cell.ljust(width) }.join("  ").rstrip }
      end

      def worst(verdicts)
        verdicts.max_by { |verdict| VERDICTS.index(verdict) } || VERDICTS.first
      end

      def headline(result)
        unchecked = result.count("unchecked")
        found = HEADLINES.fetch(result.verdict)
        return found if unchecked.zero? || result.verdict == "UNKNOWN"

        "#{found}, ❓ #{unchecked} not checked"
      end

      # Everything about one gem that is not ruled out, most urgent first.
      def details(result)
        sections = SECTIONS.flat_map do |level, title|
          found = result.findings.select { |finding| finding["level"] == level }
          next [] if found.empty?

          ["  #{title} (#{found.size})", *capped(found.map { |finding| describe(finding) })]
        end
        return [] if sections.empty?

        upgrade = result.upgrade
        ["", "#{upgrade.name} #{upgrade.before} -> #{upgrade.after}", *sections]
      end

      def describe(finding)
        sites = finding.fetch("sites", [])
        return finding["message"] if sites.empty?

        shown = sites.first(MAX_SITES).map { |site| "#{site["file"]}:#{site["line"]}" }
        shown << "#{sites.size - MAX_SITES} more" if sites.size > MAX_SITES
        "#{finding["message"]} (#{shown.join(", ")})"
      end

      def capped(lines)
        shown = lines.first(MAX_LINES).map { |line| "    #{line}" }
        shown << "    ... #{lines.size - MAX_LINES} more; use --json for all" if lines.size > MAX_LINES
        shown
      end
    end
  end
end
