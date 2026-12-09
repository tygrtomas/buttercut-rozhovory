#!/usr/bin/env ruby
# frozen_string_literal: true

# Vyčištěné a roztříděné klipy bez střižny a bez barev. Každý úsek hotového
# střihu (složka z build_cuts.rb) se vyřízne do vlastního souboru:
#   <out>/01 Intro/Intro – 01 C4801 od 0m03s.mov
#   <out>/02 Otázky/Q01 – téma/Q01 Odpovědi – 01 C4805 od 0m09s.mov
#   <out>/02 Otázky/Q01 – téma/Q01 Možná – 01 C4810 od 1m12s.mov
#
#   ruby skills/user-otazky/rozdel.rb --out "/Volumes/P7/<projekt> klipy" <složka střihu>
#   ruby skills/user-otazky/rozdel.rb --out … "Den 1=<složka>" "Den 2=<složka>"
#
# Bez překódování: originální S-Log3 10 bit, jen vyříznuté. Kamera ukládá
# skupiny snímků (GOP), takže klip začíná na posledním klíčovém snímku před
# úsekem a končí na prvním po něm: pár desetin sekundy navíc (handle).
# Přerušené vyřezávání pokračuje, kde skončilo.

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'fileutils'
require 'open3'
require 'optparse'
require 'uri'
require 'yaml'
require_relative 'build_cuts'
require File.join(Otazky::REPO_ROOT, 'lib/buttercut/media_tools')

module Rozdel
  module_function

  Clip = Struct.new(:src, :tin, :tout, :out)

  # File name in the sequence XML → full path to the footage.
  def source_paths(dir)
    Dir.glob(File.join(dir, '*.xml')).each_with_object({}) do |xml, h|
      Nokogiri::XML(File.read(xml)).xpath('//pathurl').each do |n|
        path = URI::DEFAULT_PARSER.unescape(n.text.delete_prefix('file://'))
        h[File.basename(path)] = path
      end
    end
  end

  # days: [[label or nil, cut dir]]. The rough cut (00_*) only repeats the rest.
  def plan(days, out)
    days.flat_map do |label, dir|
      paths = source_paths(dir)
      Dir.glob(File.join(dir, '*.yaml')).sort.reject { |y| File.basename(y).start_with?('00_') }.flat_map do |yaml|
        seq = YAML.safe_load_file(yaml)
        *folder, name = seq.fetch('description').split('/')
        name = [name, label].compact.join(' – ')
        seq.fetch('clips').each_with_index.map do |c, i|
          src = paths.fetch(c.fetch('source_file')) { raise ArgumentError, "#{File.basename(yaml)}: #{c['source_file']} chybí v XML" }
          tin = Otazky.parse_time(c['in_point'])
          file = format('%s – %02d %s od %dm%02ds.mov', name, i + 1, File.basename(src, '.*'), tin / 60, tin % 60)
          Clip.new(src, tin, Otazky.parse_time(c['out_point']), File.join(out, *folder, file))
        end
      end
    end
  end

  # Keyframes and bytes per second from the container index: no decoding.
  def probe(src)
    out, st = Open3.capture2(MediaTools.ffprobe, '-v', 'error', '-select_streams', 'v:0',
                             '-show_entries', 'packet=pts_time,flags', '-of', 'csv=p=0', src)
    raise "ffprobe: #{src} nejde přečíst" unless st.success?

    pk = out.lines.map { |l| t, f = l.split(','); [t.to_f, f.to_s.start_with?('K')] }
    dur = pk.map(&:first).max.to_f
    { kfs: pk.select(&:last).map(&:first).sort, dur: dur, bps: File.size(src) / [dur, 0.04].max }
  end

  # A copy can only start on a keyframe, and ends cleanly right before one.
  def gop_range(kfs, tin, tout, dur)
    [kfs.select { |k| k <= tin + 1e-3 }.max || 0.0, kfs.find { |k| k >= tout - 1e-3 } || dur]
  end

  def cut(clip, start, stop)
    FileUtils.mkdir_p(File.dirname(clip.out))
    tmp = clip.out.sub(/\.mov\z/, '.tmp.mov')
    out, st = Open3.capture2e(MediaTools.ffmpeg, '-v', 'error', '-y', '-ss', format('%.3f', start), '-i', clip.src,
                              '-t', format('%.3f', stop - start), '-map', '0:v:0', '-map', '0:a?',
                              '-c', 'copy', '-write_tmcd', '0', tmp)
    raise "ffmpeg: #{out.lines.last(3).join.strip}" unless st.success?

    File.rename(tmp, clip.out)
  end

  def free_bytes(dir)
    dir = File.dirname(dir) until File.exist?(dir)
    Open3.capture2('df', '-Pk', dir).first.lines.last.split[3].to_i * 1024
  end

  def main(argv)
    out = nil
    OptionParser.new { |o| o.on('--out DIR') { |v| out = File.expand_path(v) } }.parse!(argv)
    raise ArgumentError, 'zadej --out a složku střihu' unless out && argv.any?

    days = argv.map { |a| a.include?('=') ? a.split('=', 2) : [nil, a] }.map { |l, d| [l, File.expand_path(d)] }
    clips = plan(days, out)
    missing = clips.map(&:src).uniq.reject { |p| File.exist?(p) }
    raise ArgumentError, "chybí záběry (je SSD připojený?): #{missing.first(5).join(', ')}" if missing.any?

    probes = clips.map(&:src).uniq.to_h { |s| [s, probe(s)] }
    todo = clips.reject { |c| File.exist?(c.out) }
                .to_h { |c| [c, gop_range(probes[c.src][:kfs], c.tin, c.tout, probes[c.src][:dur])] }
    need = todo.sum { |c, (a, b)| (b - a) * probes[c.src][:bps] } * 1.05
    free = free_bytes(out)
    raise ArgumentError, format('na disku je volno %.1f GB, klipy potřebují %.1f GB. Zvol jiný --out.', free / 1e9, need / 1e9) if need > free

    spawn('caffeinate', '-i', '-w', Process.pid.to_s)
    todo.each_with_index do |(c, (a, b)), i|
      puts "[#{i + 1}/#{todo.size}] #{c.out.delete_prefix("#{out}/")}"
      cut(c, a, b)
    end
    msg = "Klipy hotové: #{clips.size}"
    system('osascript', '-e', "display notification \"#{msg}\" with title \"ButterCut\"")
    puts "#{msg} → #{out}"
    0
  rescue ArgumentError, KeyError, RuntimeError, Errno::ENOENT, OptionParser::ParseError => e
    warn "rozdel: #{e.message}"
    1
  end
end

exit Rozdel.main(ARGV) if $PROGRAM_NAME == __FILE__
