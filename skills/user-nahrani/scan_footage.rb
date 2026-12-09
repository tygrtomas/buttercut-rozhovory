#!/usr/bin/env ruby
# frozen_string_literal: true

# Kontrola záběrů před nahráním do knihovny (typicky z SSD „P7“).
#
#   ruby skills/user-nahrani/scan_footage.rb /Volumes/P7/Rozhovory \
#        [--library NAME] [--list OUT.txt] [--odkazy] [--images] [--jobs N] [--json]
#
# Najde jen skutečné klipy z kamery: vynechá skryté soubory macOS (._*), proxy
# Sony (M4ROOT/SUB), náhledy (M4ROOT/THMBNL), XML a jiné soubory. Každý klip
# změří přes ffprobe, ohlásí klipy bez zvuku, nečitelné a nepodporované, najde
# stejná jména (dvě kamery → oba „C0001.MP4“ by si v knihovně přepsaly přepis)
# a odhadne čas zpracování. Nic nezapisuje do knihovny. S --odkazy vytvoří pro
# kolidující klipy odkazy (symlinky) „<karta>_<jméno>“ v libraries/<lib>/odkazy/.
#
# Exit: 0 = v pořádku (seznam zapsán), 2 = stejná jména bez --odkazy (seznam
# nezapsán), 1 = chyba.

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'find'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

REPO_ROOT = File.realpath(__dir__).then { |d| d = File.dirname(d) until File.exist?(File.join(d, 'lib/buttercut/library.rb')) || d == '/'; d } unless defined?(REPO_ROOT)
require File.join(REPO_ROOT, 'lib/buttercut/library')

module Nahrani
  module_function

  VIDEO_EXT = Library::MEDIA_TYPES.fetch('video')[:extensions]
  IMAGE_EXT = Library::MEDIA_TYPES.fetch('image')[:extensions]
  # Containers editors can't all import natively: reported, never added.
  UNSUPPORTED_EXT = %w[mkv webm m4v mpg mpeg wmv flv 3gp braw r3d heic tif tiff gif].freeze
  SKIP_REASONS = %i[appledouble hidden proxy thumbnail image other unsupported empty].freeze

  # Naměřeno 2026-12-09 na M2 (16 GB), WhisperX turbo, CPU float32.
  TRANSCRIBE_OVERHEAD = 24.0 # s načtení modelů na klip
  TRANSCRIBE_RATE = 0.25     # × délka klipu
  PARALLEL_PENALTY = 1.15    # 2 procesy nejsou úplně 2× rychlejší
  SHEET_SECONDS = 15.0       # kontaktní arch 4K, nezávisí na délce
  SUMMARY_SECONDS = 5.0      # popis klipu (Claude), hrubý odhad

  def ext_of(path) = File.extname(path).delete_prefix('.').downcase

  def classify(path)
    base = File.basename(path)
    return :appledouble if base.start_with?('._')
    return :hidden if base.start_with?('.')

    parts = path.split('/')
    m4 = parts.index('M4ROOT')
    if m4
      return :proxy if parts[m4 + 1] == 'SUB'
      return :thumbnail if parts[m4 + 1] == 'THMBNL'
    end

    ext = ext_of(path)
    if VIDEO_EXT.include?(ext)
      File.size(path).zero? ? :empty : :video
    elsif IMAGE_EXT.include?(ext) then :image
    elsif UNSUPPORTED_EXT.include?(ext) then :unsupported
    else :other
    end
  end

  # => { videos: [...], images: [...], skipped: { reason => [paths] } }
  def collect(roots, images: false)
    found = { videos: [], images: [], skipped: Hash.new { |h, k| h[k] = [] } }
    Array(roots).each do |root|
      root = File.expand_path(root)
      raise ArgumentError, "složka ani soubor neexistuje: #{root}" unless File.exist?(root)

      Find.find(root) do |path|
        if File.directory?(path)
          Find.prune if path != root && (File.basename(path).start_with?('.') || path.end_with?('.app'))
          next
        end
        next unless File.file?(path)

        kind = classify(path)
        case kind
        when :video then found[:videos] << path
        when :image then images ? found[:images] << path : found[:skipped][:image] << path
        else found[:skipped][kind] << path
        end
      end
    end
    found[:videos] = natural_sort(found[:videos].uniq)
    found[:images] = natural_sort(found[:images].uniq)
    found
  end

  def natural_sort(paths) = paths.sort_by { |p| p.split(/(\d+)/).map { |s| s =~ /\A\d+\z/ ? s.to_i : s.downcase } }

  # => { duration:, width:, height:, fps:, codec:, audio:, size: } or nil when unreadable
  def probe(path)
    out, status = Open3.capture2e(
      MediaTools.ffprobe, '-v', 'error',
      '-show_entries', 'format=duration:stream=codec_type,codec_name,width,height,avg_frame_rate',
      '-of', 'json', path
    )
    return nil unless status.success?

    data = JSON.parse(out)
    streams = data['streams'] || []
    video = streams.find { |s| s['codec_type'] == 'video' }
    duration = data.dig('format', 'duration').to_f
    return nil if video.nil? || duration <= 0

    num, den = video['avg_frame_rate'].to_s.split('/').map(&:to_f)
    {
      duration: duration,
      width: video['width'], height: video['height'],
      fps: den.to_f.positive? ? (num / den).round(2) : nil,
      codec: video['codec_name'],
      audio: streams.any? { |s| s['codec_type'] == 'audio' },
      size: File.size(path)
    }
  rescue JSON::ParserError
    nil
  end

  def probe_all(paths, threads: 4)
    queue = Queue.new
    paths.each { |p| queue << p }
    results = {}
    lock = Mutex.new
    Array.new([threads, paths.size].min) do
      Thread.new do
        while (path = (queue.pop(true) rescue nil))
          info = probe(path)
          lock.synchronize { results[path] = info }
        end
      end
    end.each(&:join)
    results
  end

  # Folder that names the card: the one above PRIVATE (Sony layout), else the parent.
  def card_of(path)
    parts = path.split('/')
    i = parts.index('PRIVATE')
    name = i && i.positive? ? parts[i - 1] : parts[-2]
    name.to_s.gsub(/[^\p{L}\p{N}_-]+/, '_').gsub(/_+/, '_').delete_prefix('_').delete_suffix('_')
  end

  def key_of(path) = Library.clip_key(File.basename(path)).downcase

  # Decide what gets added. Clip names must be unique in a library: every
  # artifact (transcript, contact sheet, summary) is named after the clip.
  # => { add:, already:, clashes: { key => [new paths] }, links: [[link, target]] }
  def plan(paths, existing_paths:, link_dir: nil)
    existing_real = existing_paths.map { |p| real(p) }
    already, fresh = paths.partition { |p| existing_real.include?(real(p)) }
    taken = existing_paths.map { |p| key_of(p) }

    groups = fresh.group_by { |p| key_of(p) }
    clashing = groups.select { |key, list| list.size > 1 || taken.include?(key) }

    if clashing.any? && link_dir.nil?
      return { add: [], already: already, clashes: clashing, links: [] }
    end

    links = []
    add = fresh.map do |path|
      next path unless clashing.key?(key_of(path))

      link = File.join(link_dir, "#{card_of(path)}_#{File.basename(path)}")
      links << [link, path]
      link
    end
    final_keys = add.map { |p| key_of(p) } + taken
    dup = final_keys.tally.select { |_, n| n > 1 }.keys
    unless dup.empty?
      return { add: [], already: already, links: [],
               clashes: dup.to_h { |k| [k, add.select { |p| key_of(p) == k }] } }
    end

    { add: add, already: already, clashes: {}, links: links }
  end

  def real(path) = File.exist?(path) ? File.realpath(path) : path

  def make_links!(links)
    links.each do |link, target|
      FileUtils.mkdir_p(File.dirname(link))
      if File.symlink?(link)
        next if File.readlink(link) == target

        raise ArgumentError, "odkaz #{link} už vede jinam (#{File.readlink(link)})"
      end
      raise ArgumentError, "#{link} už existuje a není to odkaz" if File.exist?(link)

      File.symlink(target, link)
    end
  end

  # Seconds per phase for clips of the given durations.
  def estimate(durations, jobs:)
    jobs = [jobs.to_i, 1].max
    n = durations.size
    prepis = durations.sum { |d| TRANSCRIBE_OVERHEAD + TRANSCRIBE_RATE * d } / jobs * (jobs > 1 ? PARALLEL_PENALTY : 1.0)
    archy = SHEET_SECONDS * n / jobs
    popisy = SUMMARY_SECONDS * n
    { prepis: prepis, archy: archy, popisy: popisy, celkem: prepis + archy + popisy }
  end

  def hm(seconds)
    m = (seconds / 60.0).round
    m < 60 ? "#{m} min" : "#{m / 60} h #{m % 60} min"
  end

  def klipy(n) = "#{n} #{n == 1 ? 'klip' : (2..4).cover?(n) ? 'klipy' : 'klipů'}"

  def gb(bytes) = format('%.1f GB', bytes / 1e9).tr('.', ',')

  def free_bytes(dir)
    out, status = Open3.capture2('df', '-Pk', dir)
    line = status.success? && out.lines[1]
    line ? line.split[3].to_i * 1024 : nil
  end

  def names(paths, max = 8)
    list = paths.first(max).map { |p| File.basename(p) }
    list << "… a #{paths.size - max} dalších" if paths.size > max
    list.join(', ')
  end

  def format_label(info)
    fps = info[:fps] && (info[:fps] % 1).zero? ? info[:fps].to_i : info[:fps]
    "#{info[:width]}×#{info[:height]} #{fps}p #{info[:codec]}"
  end

  def report(roots:, found:, infos:, plan:, est:, jobs:, list_path:, library:)
    readable = found[:videos].select { |p| infos[p] }
    unreadable = found[:videos] - readable
    adding = plan[:add].map { |p| plan[:links].to_h.fetch(p, p) }.select { |p| infos[p] }
    size = adding.sum { |p| infos[p][:size] }
    duration = adding.sum { |p| infos[p][:duration] }
    sk = found[:skipped]

    lines = []
    lines << "Kontrola záběrů: #{roots.join(', ')}#{library ? " → knihovna #{library}" : ''}"
    lines << "Klipy k nahrání: #{adding.size} (#{gb(size)}, #{hm(duration)} záběrů)"
    adding.group_by { |p| format_label(infos[p]) }.sort_by { |_, v| -v.size }.each do |label, v|
      lines << "  #{label}: #{klipy(v.size)}"
    end
    photos = plan[:add].count { |p| Library.media_type_of(p) == 'image' }
    lines << "Fotky k nahrání: #{photos}" if photos.positive?
    lines << "Už v knihovně (přeskočeno): #{plan[:already].size}" if plan[:already].any?
    left_out = {
      'skrytých souborů macOS (._)' => sk[:appledouble].size, 'proxy z kamery (SUB)' => sk[:proxy].size,
      'náhledů (THMBNL)' => sk[:thumbnail].size, 'fotek' => sk[:image].size,
      'ostatních souborů (XML apod.)' => sk[:other].size + sk[:hidden].size
    }.reject { |_, n| n.zero? }
    lines << "Vynecháno: #{left_out.map { |k, n| "#{n} #{k}" }.join(', ')}" if left_out.any?
    no_audio = adding.reject { |p| infos[p][:audio] }
    lines << "Bez zvuku (nebude přepis): #{names(no_audio)}" if no_audio.any?
    lines << "Nečitelné (vynechány): #{names(unreadable)}" if unreadable.any?
    lines << "Prázdné soubory (vynechány): #{names(sk[:empty])}" if sk[:empty].any?
    lines << "Nepodporovaný formát (vynechány): #{names(sk[:unsupported])}" if sk[:unsupported].any?
    if plan[:clashes].any?
      lines << 'STEJNÁ JMÉNA (nutno vyřešit, jinak by si klipy přepsaly přepisy):'
      plan[:clashes].each_value do |paths|
        lines << "  #{File.basename(paths.first)}: #{paths.map { |p| card_of(p) }.join(', ')}"
      end
      lines << '  → spusť znovu s --library <knihovna> --odkazy (klipy dostanou jména <karta>_<klip>)'
    end
    lines << "Přejmenováno odkazem: #{klipy(plan[:links].size)} (#{names(plan[:links].map(&:first))})" if plan[:links].any?
    lines << "Odhad zpracování (#{jobs} najednou): přepis ~#{hm(est[:prepis])}, kontaktní archy ~#{hm(est[:archy])}, " \
             "popisy ~#{hm(est[:popisy])} → celkem ~#{hm(est[:celkem])}"
    free = free_bytes(REPO_ROOT)
    lines << "Místo na Macu: volno #{gb(free)}, analýza zabere ~#{gb(adding.size * 300_000)}" if free
    lines << "Seznam pro nahrání: #{list_path}" if list_path && plan[:clashes].empty?
    lines.join("\n")
  end

  def parse_args(argv)
    opts = { roots: [], library: nil, list: nil, odkazy: false, images: false, jobs: nil, json: false }
    OptionParser.new do |o|
      o.banner = 'Usage: scan_footage.rb <složka|klip>... [--library NAME] [--list OUT] [--odkazy] [--images] [--jobs N] [--json]'
      o.on('--library NAME') { |v| opts[:library] = v }
      o.on('--list PATH') { |v| opts[:list] = File.expand_path(v) }
      o.on('--odkazy') { opts[:odkazy] = true }
      o.on('--images') { opts[:images] = true }
      o.on('--jobs N', Integer) { |v| opts[:jobs] = v }
      o.on('--json') { opts[:json] = true }
    end.parse!(argv)
    opts[:roots] = argv.map { |p| File.expand_path(p) }
    raise ArgumentError, 'zadej aspoň jednu složku nebo klip' if opts[:roots].empty?
    raise ArgumentError, '--odkazy potřebuje --library' if opts[:odkazy] && opts[:library].nil?

    opts
  end

  def main(argv)
    opts = parse_args(argv)
    Dir.chdir(REPO_ROOT)
    library = opts[:library] && Library.find(opts[:library])
    existing = library ? library.media.map { |m| m['path'] } : []
    jobs = opts[:jobs] || Settings.load.parallel_jobs

    found = collect(opts[:roots], images: opts[:images])
    infos = probe_all(found[:videos])
    readable = found[:videos].select { |p| infos[p] }
    link_dir = opts[:odkazy] ? File.join(Library::LIBRARIES_ROOT, opts[:library], 'odkazy') : nil
    result = plan(readable + found[:images], existing_paths: existing, link_dir: link_dir)
    targets = result[:links].to_h
    durations = result[:add].filter_map { |p| infos[targets.fetch(p, p)]&.dig(:duration) }
    est = estimate(durations, jobs: jobs)

    if result[:clashes].empty?
      make_links!(result[:links])
      File.write(opts[:list], result[:add].map { |p| "#{p}\n" }.join) if opts[:list]
    end

    if opts[:json]
      puts JSON.pretty_generate(
        add: result[:add], already: result[:already], clashes: result[:clashes], links: result[:links],
        skipped: found[:skipped], unreadable: found[:videos] - readable,
        no_audio: result[:add].select { |p| (i = infos[targets.fetch(p, p)]) && !i[:audio] },
        estimate_seconds: est, list: result[:clashes].empty? ? opts[:list] : nil
      )
    else
      puts report(roots: opts[:roots], found: found, infos: infos, plan: result, est: est,
                  jobs: jobs, list_path: opts[:list], library: opts[:library])
    end
    result[:clashes].empty? ? 0 : 2
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    exit Nahrani.main(ARGV)
  rescue ArgumentError, OptionParser::ParseError => e
    warn "scan_footage: #{e.message}"
    exit 1
  end
end
