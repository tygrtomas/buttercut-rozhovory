#!/usr/bin/env ruby
# Turns a question map (libraries/<lib>/otazky.yaml) into Premiere-ready
# sequences: rough cut, intro, one bin per question (answers + maybes), outro.
# Cut points snap to WhisperX word timings so no word is ever clipped.
#
#   ruby skills/user-otazky/build_cuts.rb <library> [--map PATH] [--no-export]
#
# Output: libraries/<lib>/cuts/otazky_<timestamp>/ with one cut YAML per
# sequence, one XML per sequence, the merged <lib>_otazky.xml (bins), and
# report.md (storyboard). Prints a JSON summary.
# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'json'
require 'yaml'
require 'optparse'
require 'rbconfig'
require_relative 'merge_bins'

module Otazky
  REPO_ROOT = File.realpath(__dir__).then { |d| d = File.dirname(d) until File.exist?(File.join(d, 'lib/buttercut/library.rb')) || d == '/'; d }
  PRE = 0.20   # pre-roll before the first word
  POST = 0.30  # tail after the last word
  SENTENCE_SLACK = 3 # a cut within this many words of a sentence edge takes the whole sentence
  Word = Struct.new(:start, :end, :word, :seg)

  module_function

  def parse_time(value)
    return value.to_f if value.is_a?(Numeric)

    parts = value.to_s.strip.split(':')
    raise ArgumentError, "bad time #{value.inspect}" if parts.empty? || parts.size > 3 ||
                                                         parts.any? { |p| p !~ /\A\d+(\.\d+)?\z/ }

    parts.map(&:to_f).reduce(0.0) { |acc, p| acc * 60 + p }
  end

  def fmt(seconds)
    cs = (seconds * 100).round
    format('%02d:%02d:%02d.%02d', cs / 360_000, (cs / 6000) % 60, (cs / 100) % 60, cs % 100)
  end

  # Widen [in, out] to whole words, add handles, stop halfway to neighbours.
  # Returns [in, out, spoken_text].
  def snap(in_t, out_t, words, duration: nil)
    raise ArgumentError, "out (#{out_t}) must be after in (#{in_t})" unless out_t > in_t

    inside = words.each_index.select { |i| words[i].end > in_t && words[i].start < out_t }
    if inside.empty?
      new_in = [in_t, 0.0].max
      new_out = duration ? [out_t, duration].min : out_t
      return [new_in, new_out, '']
    end

    first, last = to_sentence_edges(words, inside.first, inside.last)
    lower = first.zero? ? 0.0 : (words[first - 1].end + words[first].start) / 2
    upper = last == words.size - 1 ? Float::INFINITY : (words[last].end + words[last + 1].start) / 2
    new_in = [words[first].start - PRE, lower].max
    new_out = [words[last].end + POST, upper].min
    new_out = [new_out, duration].min if duration
    [new_in, new_out, words[first..last].map { |w| w.word.strip }.join(' ')]
  end

  # WhisperX segments are sentences: pull a near-miss cut out to the sentence
  # start/end so "V firme radi…" doesn't lose its "V".
  def to_sentence_edges(words, first, last)
    seg = words[first].respond_to?(:seg) && words[first].seg
    if seg
      start = first
      start -= 1 while start.positive? && words[start - 1].seg == seg
      first = start if first - start <= SENTENCE_SLACK
    end
    seg = words[last].respond_to?(:seg) && words[last].seg
    if seg
      stop = last
      stop += 1 while stop < words.size - 1 && words[stop + 1].seg == seg
      last = stop if stop - last <= SENTENCE_SLACK
    end
    [first, last]
  end

  def clip_for(seg, words_for:, durations:)
    src = seg.fetch('source_file')
    i, o, text = snap(parse_time(seg.fetch('in')), parse_time(seg.fetch('out')),
                      words_for.call(src), duration: durations[src])
    { 'source_file' => src, 'in_point' => fmt(i), 'out_point' => fmt(o),
      'dialogue' => text, 'visual_description' => "[#{seg['duvod']}]" }
  end

  def pick(segs, rating, **ctx)
    Array(segs).select { |s| s.fetch('hodnoceni', 'keep').to_s.downcase == rating }
               .map { |s| clip_for(s, **ctx) }
  end

  # → [{file:, bin:, clips: [cut-yaml clip hashes]}] in bin order, empties dropped.
  def plan(map, words_for:, durations:)
    ctx = { words_for: words_for, durations: durations }
    questions = Array(map['otazky']).sort_by { |q| q.fetch('cislo').to_i }
    seqs = []
    intro, outro = pick(map['intro'], 'keep', **ctx), pick(map['outro'], 'keep', **ctx)
    keeps = questions.map { |q| [q, pick(q['segmenty'], 'keep', **ctx)] }
    seqs << { file: '00_hruby_strih', bin: '00 Hrubý střih', clips: intro + keeps.flat_map(&:last) + outro }
    seqs << { file: '01_intro', bin: '01 Intro/Intro', clips: intro }
    seqs << { file: '01_intro_maybe', bin: '01 Intro/Intro – možná', clips: pick(map['intro'], 'maybe', **ctx) }
    keeps.each do |q, clips|
      n = format('Q%02d', q['cislo'].to_i)
      folder = "02 Otázky/#{n} – #{q['tema'].to_s.tr('/', '-').strip}"
      seqs << { file: "#{n.downcase}_keep", bin: "#{folder}/#{n} Odpovědi", clips: clips }
      seqs << { file: "#{n.downcase}_maybe", bin: "#{folder}/#{n} Možná", clips: pick(q['segmenty'], 'maybe', **ctx) }
    end
    seqs << { file: '03_outro', bin: '03 Outro/Outro', clips: outro }
    seqs << { file: '03_outro_maybe', bin: '03 Outro/Outro – možná', clips: pick(map['outro'], 'maybe', **ctx) }
    seqs.reject { |s| s[:clips].empty? }
  end

  def seconds(clip) = parse_time(clip['out_point']) - parse_time(clip['in_point'])

  def cut_yaml(seq)
    total = seq[:clips].sum { |c| seconds(c) }
    { 'description' => seq[:bin], 'clips' => seq[:clips],
      'metadata' => { 'created_date' => Time.now.strftime('%Y-%m-%d %H:%M:%S'), 'total_duration' => fmt(total) } }
  end

  def report(map, seqs)
    lines = ["# Storyboard — mapa otázek\n"]
    sections = [['Intro', map['intro']]] +
               Array(map['otazky']).sort_by { |q| q['cislo'].to_i }
                                   .map { |q| [format('Q%02d – %s', q['cislo'].to_i, q['tema']), q['segmenty'], q['text']] } +
               [['Outro', map['outro']]]
    sections.each do |title, segs, text|
      lines << "\n## #{title}\n"
      lines << "_#{text}_\n" if text
      lines << "| hodnocení | klip | in | out | důvod |\n|---|---|---|---|---|"
      Array(segs).each do |s|
        lines << "| #{s['hodnoceni']} | #{s['source_file']} | #{s['in']} | #{s['out']} | #{s['duvod']} |"
      end
    end
    lines << "\n## Sekvence\n"
    seqs.each { |s| lines << "- #{s[:bin]} — #{s[:clips].size} klipů, #{fmt(s[:clips].sum { |c| seconds(c) })}" }
    lines.join("\n") + "\n"
  end

  def load_words(path)
    return [] unless path && File.exist?(path)

    JSON.parse(File.read(path)).fetch('segments', []).each_with_index.flat_map do |s, seg|
      (s['words'] || []).select { |w| w['start'] && w['end'] }
                        .map { |w| Word.new(w['start'].to_f, w['end'].to_f, w['word'].to_s, seg) }
    end
  end

  def build!(library_name, map_path: nil, export: true)
    Dir.chdir(REPO_ROOT)
    require_relative File.join(REPO_ROOT, 'lib/buttercut/library')
    lib = Library.find(library_name)
    map_path ||= File.join(lib.dir, 'otazky.yaml')
    map = YAML.load_file(map_path)
    media = lib.media.to_h { |m| [File.basename(m['path'].to_s), m] }

    all_segs = Array(map['intro']) + Array(map['outro']) + Array(map['otazky']).flat_map { |q| Array(q['segmenty']) }
    unknown = all_segs.map { |s| s['source_file'] }.uniq - media.keys
    raise ArgumentError, "klipy nejsou v knihovně: #{unknown.join(', ')}" unless unknown.empty?

    transcripts = File.join(lib.dir, 'transcripts')
    words_for = Hash.new do |h, src|
      name = media[src]['transcript'].to_s
      name = "#{File.basename(src, '.*')}.json" if name.empty?
      h[src] = load_words(File.join(transcripts, File.basename(name)))
    end
    durations = Hash.new { |h, src| h[src] = (Float(Library.probe_duration(media[src]['path'])) rescue nil) }
    seqs = plan(map, words_for: ->(src) { words_for[src] }, durations: durations)

    out_dir = File.join('libraries', library_name, 'cuts', "otazky_#{Time.now.strftime('%Y%m%d_%H%M%S')}")
    FileUtils.mkdir_p(out_dir)
    seqs.each { |s| File.write(File.join(out_dir, "#{s[:file]}.yaml"), cut_yaml(s).to_yaml) }
    File.write(File.join(out_dir, 'report.md'), report(map, seqs))

    merged = nil
    if export
      seqs.each do |s|
        yaml, xml = %w[yaml xml].map { |ext| File.join(out_dir, "#{s[:file]}.#{ext}") }
        ok = system(RbConfig.ruby, 'lib/buttercut/export.rb', '--editor', 'premiere', yaml, xml)
        raise "export selhal: #{yaml}" unless ok
      end
      merged = File.join(out_dir, "#{library_name}_otazky.xml")
      File.write(merged, MergeBins.merge(seqs.map { |s| [s[:bin], File.join(out_dir, "#{s[:file]}.xml")] }).to_xml(indent: 2))
    end

    { 'dir' => File.expand_path(out_dir), 'xml' => merged && File.expand_path(merged),
      'report' => File.expand_path(File.join(out_dir, 'report.md')),
      'sequences' => seqs.map { |s| { 'bin' => s[:bin], 'clips' => s[:clips].size,
                                        'duration' => fmt(s[:clips].sum { |c| seconds(c) }) } } }
  end
end

if $PROGRAM_NAME == __FILE__
  require 'fileutils'
  opts = { export: true }
  parser = OptionParser.new do |o|
    o.banner = 'Usage: build_cuts.rb <library> [--map PATH] [--no-export]'
    o.on('--map PATH') { |v| opts[:map] = File.expand_path(v) }
    o.on('--no-export') { opts[:export] = false }
  end
  parser.parse!
  abort(parser.banner) unless ARGV.size == 1
  begin
    puts JSON.pretty_generate(Otazky.build!(ARGV[0], map_path: opts[:map], export: opts[:export]))
  rescue ArgumentError, KeyError, RuntimeError, Errno::ENOENT => e
    warn "build_cuts: #{e.message}"
    exit 1
  end
end
