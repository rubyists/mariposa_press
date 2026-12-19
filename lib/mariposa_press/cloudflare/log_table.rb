# frozen_string_literal: true

module Rubyists
  module MariposaPress
    module Cloudflare
      # Formats Cloudflare Zero Trust Access audit rows into aligned terminal columns.
      module LogTable
        module_function

        # Formats raw Cloudflare access log hashes as aligned lines.
        #
        # @param rows [Array<Hash>] Cloudflare `access_requests` items.
        #
        # @return [String]
        def format(rows)
          cells = rows.map { |row| row_cells(row) }
          widths = column_widths(cells)
          cells.map { |row| format_row(row, widths) }.join("\n")
        end

        # Extracts the five display columns from one access request hash.
        #
        # @param row [Hash] Raw log entry.
        #
        # @return [Array<String>]
        def row_cells(row)
          [
            row['created_at'].to_s,
            row['allowed'] ? 'ALLOW' : 'DENY',
            (row['user_email'] || '-').to_s,
            (row['app_domain'] || '-').to_s,
            (row['action'] || '-').to_s,
          ]
        end

        # Computes maximum width for each column.
        #
        # @param cells [Array<Array<String>>] Table rows.
        #
        # @return [Array<Integer>]
        def column_widths(cells)
          (0...5).map { |col| cells.map { |row| row[col].length }.max || 0 }
        end

        # Pads all columns except the trailing column and joins with two spaces.
        #
        # @param row [Array<String>] Single row of cells.
        # @param widths [Array<Integer>] Column widths.
        #
        # @return [String]
        def format_row(row, widths)
          row.each_with_index.map { |val, idx| idx == 4 ? val : val.ljust(widths[idx]) }.join('  ')
        end
      end
    end
  end
end
