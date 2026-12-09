#!/usr/bin/env ruby
# frozen_string_literal: true

# Strojová kontrola hotového střihu (místo agenta Kontrolora při běžné kontrole).
#   ruby skills/user-otazky/check_cut.rb libraries/<lib>/cuts/otazky_<čas>
# Vypíše STAV a seznam [CHYBA]/[VAROVÁNÍ]/[INFO]. Exit 1 = aspoň jedna chyba.

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'open3'
require 'yaml'
require_relative 'build_cuts'

module Kontrola
  module_function

  MIN_LEN = 1.5
  MAX_LEN = 90.0
  OUTRO = /nice day|najs|nais dej/i

  def t(v) = Otazky.parse_time(v)

  # A word straddling a cut point is clipped (WhisperX timings ±10 ms).
  def clipped_word(words, at)
    words.find { |w| w.start < at - 0.01 && w.end > at + 0.01 }
  end

  def clip_problems(file, clip, words)
    name = "#{file} – #{clip['source_file']}"
    i, o = t(clip['in_point']), t(clip['out_point'])
    out = []
    { 'in' => i, 'out' => o }.each do |label, at|
      w = clipped_word(words, at) or next
      out << "[CHYBA] #{name} #{label} #{Otazky.fmt(at)} usekne slovo „#{w.word.strip}“ (#{w.start.round(2)}–#{w.end.round(2)})"
    end
    len = o - i
    out << "[VAROVÁNÍ] #{name} #{clip['in_point']} je krátké (#{len.round(1)} s)" if len < MIN_LEN
    out << "[VAROVÁNÍ] #{name} #{clip['in_point']} je dlouhé (#{len.round} s)" if len > MAX_LEN
    text = clip['dialogue'].to_s.strip
    if text.empty?
      out << "[VAROVÁNÍ] #{name} #{clip['in_point']} je bez řeči"
    elsif text.match?(/\A\p{Ll}/) || !text.match?(/[.!?…]["“”]?\z/)
      out << "[VAROVÁNÍ] #{name} #{clip['in_point']} možná useknutá věta: „#{text[0, 40]}…“"
    end
    out
  end

  # Same take used in two bins (overlap over half of the shorter one).
  def duplicates(cuts)
    spans = cuts.reject { |f, _| f.start_with?('00_') || f.include?('maybe') }
                .flat_map { |f, clips| clips.map { |c| [f, c['source_file'], t(c['in_point']), t(c['out_point'])] } }
    spans.combination(2).filter_map do |a, b|
      next if a[0] == b[0] || a[1] != b[1]

      overlap = [a[3], b[3]].min - [a[2], b[2]].max
      next unless overlap > 0.5 * [a[3] - a[2], b[3] - b[2]].min

      "[VAROVÁNÍ] #{a[1]} #{Otazky.fmt(a[2])} je v #{a[0]} i #{b[0]}"
    end
  end

  def missing_answers(map)
    Array(map['otazky']).reject { |q| Array(q['segmenty']).any? { |s| s.fetch('hodnoceni', 'keep') == 'keep' } }
                        .map { |q| format('[VAROVÁNÍ] Q%02d (%s) nemá žádnou keep odpověď', q['cislo'].to_i, q['tema']) }
  end

  def outro_hint(cuts, transcripts_dir)
    return [] if cuts.key?('03_outro')

    hits = Dir.glob(File.join(transcripts_dir, '*.json')).reject { |p| File.basename(p).start_with?('visual_') }
              .select { |p| File.read(p).match?(OUTRO) }.map { |p| File.basename(p, '.json') }
    return ['[INFO] outro chybí ani v přepisech není → dodělá se jako grafika'] if hits.empty?

    ["[VAROVÁNÍ] outro chybí, ale „nice day“ zní v: #{hits.join(', ')}"]
  end

  def check(dir, map:, words_for:, transcripts_dir:)
    cuts = Dir.glob(File.join(dir, '*.yaml')).sort.to_h do |p|
      [File.basename(p, '.yaml'), YAML.safe_load_file(p).fetch('clips', [])]
    end
    cuts.flat_map { |f, clips| clips.flat_map { |c| clip_problems(f, c, words_for.call(c['source_file'])) } } +
      duplicates(cuts) + missing_answers(map) + outro_hint(cuts, transcripts_dir)
  end

  def main(dir)
    lib_dir = File.expand_path('../..', dir)
    lib = Library.find(File.basename(lib_dir))
    words = Hash.new { |h, src| h[src] = Otazky.load_words(lib.field_path('transcript', src)) }
    found = check(dir, map: YAML.safe_load_file(File.join(lib_dir, 'otazky.yaml')),
                       words_for: words.method(:[]), transcripts_dir: File.join(lib_dir, 'transcripts'))
    xml = Dir.glob(File.join(dir, '*_otazky.xml')).first
    found << '[CHYBA] chybí sloučené XML' unless xml
    if xml
      out, st = Open3.capture2e(RbConfig.ruby, File.join(__dir__, 'check_xml.rb'), xml)
      found += out.lines.map { |l| "[CHYBA] XML: #{l.strip}" } unless st.success?
    end
    found += lib.verify_media['media'].reject { |m| m['status'] == 'ok' }
                .map { |m| "[CHYBA] záběr #{m['filename']} není dostupný (#{m['status']})" }
    stav = if found.any? { |f| f.start_with?('[CHYBA]') } then 'CHYBY'
           elsif found.any? { |f| f.start_with?('[VAROVÁNÍ]') } then 'VAROVÁNÍ'
           else 'OK'
           end
    puts "STAV: #{stav}", found
    stav == 'CHYBY' ? 1 : 0
  end
end

if $PROGRAM_NAME == __FILE__
  dir = File.expand_path(ARGV.fetch(0) { abort 'Usage: check_cut.rb <složka střihu>' })
  require File.join(Otazky::REPO_ROOT, 'lib/buttercut/library')
  Dir.chdir(Otazky::REPO_ROOT)
  exit Kontrola.main(dir)
end
