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
          report ? report.fetch("verdict") : "UNKNOWN"
        end

        def affected_calls
          report ? report.fetch("affected_calls", []) : []
        end

        def uncertainties
          report ? report.fetch("uncertainties", []) : [error]
        end

        def to_h
          {
            name: upgrade.name,
            before: upgrade.before,
            after: upgrade.after,
            verdict: verdict,
            error: error,
            report: report
          }
        end
      end

      MAX_LINES = 5

      attr_reader :results

      def initialize(results, **)
        @results = results.sort_by { |result| [-VERDICTS.index(result.verdict), result.upgrade.name] }
      end

      # The worst verdict; SAFE when there was nothing to upgrade.
      def verdict
        results.map(&:verdict).max_by { |verdict| VERDICTS.index(verdict) } || VERDICTS.first
      end

      def exit_status
        VERDICTS.index(verdict)
      end

      def to_json(*)
        JSON.pretty_generate(verdict: verdict, upgrades: results.map(&:to_h))
      end

      def to_s
        return "No gem upgrades to analyze.\n" if results.empty?

        rows = results.map do |result|
          upgrade = result.upgrade
          [
            upgrade.name,
            "#{upgrade.before} -> #{upgrade.after}",
            result.verdict,
            result.affected_calls.size.to_s,
            result.uncertainties.size.to_s
          ]
        end
        lines = table([%w[gem upgrade verdict calls unknowns], *rows])
        results.each { |result| lines.concat(details(result)) }
        lines << ""
        lines << "Overall: #{verdict}"
        lines << "Checks calls from this project into each gem. Calls between gems are not analyzed."
        "#{lines.join("\n")}\n"
      end

      private

      def table(rows)
        widths = rows.transpose.map { |column| column.map(&:size).max }
        rows.map { |row| row.zip(widths).map { |cell, width| cell.ljust(width) }.join("  ").rstrip }
      end

      def details(result)
        return ["", "#{result.upgrade.name}: #{result.error}"] if result.error

        calls = result.affected_calls.map do |affected|
          call = affected.fetch("call")
          change = affected.fetch("change")
          "#{call["file"]}:#{call["line"]} #{change["symbol_id"]} (#{change["kind"]}, #{affected["matched_by"]})"
        end
        unknowns = result.uncertainties.map { |reason| "unknown: #{reason}" }
        return [] if calls.empty? && unknowns.empty?

        ["", "#{result.upgrade.name}:", *capped(calls), *capped(unknowns)]
      end

      def capped(lines)
        shown = lines.first(MAX_LINES).map { |line| "  #{line}" }
        shown << "  ... #{lines.size - MAX_LINES} more; use --json for all" if lines.size > MAX_LINES
        shown
      end
    end
  end
end
