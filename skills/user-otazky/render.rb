#!/usr/bin/env ruby
# frozen_string_literal: true

# Hotová MP4 bez střižny. Každý klip hotového střihu (složka z build_cuts.rb)
# projde LUTem a vznikne:
#   <out>/00 Hrubý střih.mp4
#   <out>/02 Otázky/Q01 – téma/Q01 Odpovědi.mp4               celá otázka
#   <out>/02 Otázky/Q01 – téma/Q01 Odpovědi – 01 C4805.mp4    každá odpověď zvlášť
#
#   ruby skills/user-otazky/render.rb --lut libraries/<lib>/color/slog3_clean.cube \
#     --out "/Volumes/P7/<projekt> výstupy" <složka střihu>  (nebo "Den 2=<složka>" …)
#     [--maybe] [--vyska 1080]
#
# Vlastní korekce klipu: <složka LUTu>/klipy/<klip>.cube (např. klipy/C4805.cube)
# se použije místo hlavního LUTu. Přerušený render pokračuje, kde skončil.

Encoding.default_external = Encoding::UTF_8 # shells without LANG read files as ASCII
require 'digest'
require 'fileutils'
require 'open3'
require 'optparse'
require 'uri'
require 'yaml'
require_relative 'build_cuts'
require File.join(Otazky::REPO_ROOT, 'lib/buttercut/media_tools')

module Render
  module_function

  AUDIO = %w[-c:a aac -b:a 256k -movflags +faststart].freeze
  Seg = Struct.new(:src, :tin, :tout, :lut) do
    def dur = tout - tin
  end

  def mbps(height) = (height || 2160) >= 2160 ? 45 : 12
  def quote(path) = "'#{path.gsub("'") { %q('\'') }}'"

  # File name in the sequence XML → full path to the footage.
  def source_paths(dir)
    Dir.glob(File.join(dir, '*.xml')).each_with_object({}) do |xml, h|
      Nokogiri::XML(File.read(xml)).xpath('//pathurl').each do |n|
        path = URI::DEFAULT_PARSER.unescape(n.text.delete_prefix('file://'))
        h[File.basename(path)] = path
      end
    end
  end

  def clip_lut(lut, src)
    own = File.join(File.dirname(lut), 'klipy', "#{File.basename(src, '.*')}.cube")
    File.exist?(own) ? own : lut
  end

  # days: [[label or nil, cut dir]] → sequences to write.
  def plan(days, lut, maybe: false)
    days.flat_map do |label, dir|
      paths = source_paths(dir)
      Dir.glob(File.join(dir, '*.yaml')).sort.filter_map do |yaml|
        stem = File.basename(yaml, '.yaml')
        next if stem.include?('maybe') && !maybe

        seq = YAML.safe_load_file(yaml)
        *folder, name = seq.fetch('description').split('/')
        segs = seq.fetch('clips').map do |c|
          src = paths.fetch(c.fetch('source_file')) { raise ArgumentError, "#{stem}: #{c['source_file']} chybí v XML" }
          Seg.new(src, Otazky.parse_time(c['in_point']), Otazky.parse_time(c['out_point']), clip_lut(lut, src))
        end
        { folder: folder, name: [name, label].compact.join(' – '), segs: segs,
          parts: !stem.start_with?('00_') && segs.size > 1 }
      end
    end
  end

  # Sony XAVC uses the BT.709 matrix; say so instead of letting ffmpeg guess.
  # Smaller output: shrink first, so the LUT works on 4× fewer pixels.
  def vf(lut, height)
    "#{"scale=-2:#{height}," if height}scale=in_color_matrix=bt709:in_range=tv,format=gbrp16le," \
      "lut3d=file=#{quote(lut)}:interp=tetrahedral,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"
  end

  def run(*cmd)
    out, st = Open3.capture2e(MediaTools.ffmpeg, '-v', 'error', '-y', *cmd)
    raise "ffmpeg: #{out.lines.last(3).join.strip}" unless st.success?
  end

  # Video is encoded once here; everything after is a copy. PCM audio so the
  # joins stay clean, with a 10 ms fade against clicks at the cut.
  def render_seg(seg, out, height)
    fade = [0.01, seg.dur / 4].min
    run('-ss', format('%.3f', seg.tin), '-i', seg.src, '-t', format('%.3f', seg.dur),
        '-map', '0:v:0', '-map', '0:a:0', '-vf', vf(seg.lut, height),
        '-c:v', 'h264_videotoolbox', '-b:v', "#{mbps(height)}M", '-profile:v', 'high',
        '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', # in the stream itself,
        '-bsf:v', 'h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1', # so copies keep it
        '-af', format('afade=t=in:d=%<f>.3f,afade=t=out:st=%<s>.3f:d=%<f>.3f', f: fade, s: seg.dur - fade),
        '-c:a', 'pcm_s16le', "#{out}.tmp.mov")
    File.rename("#{out}.tmp.mov", out)
  end

  def assemble(files, out)
    FileUtils.mkdir_p(File.dirname(out))
    list = "#{out}.txt"
    File.write(list, files.map { |f| "file #{quote(f)}\n" }.join)
    run('-f', 'concat', '-safe', '0', '-i', list, '-c:v', 'copy', *AUDIO, "#{out}.tmp.mp4")
    File.rename("#{out}.tmp.mp4", out)
  ensure
    FileUtils.rm_f(list)
  end

  # Segments + sequences + single answers + rough cut ≈ 4× the footage used.
  def check_space!(out, segs, height)
    dir = out
    dir = File.dirname(dir) until File.exist?(dir)
    free = Open3.capture2('df', '-Pk', dir).first.lines.last.split[3].to_i * 1024
    need = segs.sum(&:dur) * (mbps(height) + 2) / 8 * 1e6 * 4
    return if need < free

    raise ArgumentError, format('na %s je volno %.1f GB, render potřebuje asi %.1f GB. Zvol jiný --out (SSD) nebo --vyska 1080.',
                                dir, free / 1e9, need / 1e9)
  end

  def key(seg, height)
    Digest::SHA1.hexdigest([seg.src, seg.tin, seg.tout, seg.lut, File.mtime(seg.lut).to_i, height].join('|'))[0, 16]
  end

  def render(seqs, out, height)
    segs = seqs.flat_map { |s| s[:segs] }.uniq
    missing = segs.map(&:src).uniq.reject { |p| File.exist?(p) }
    raise ArgumentError, "chybí záběry (je SSD připojený?): #{missing.first(5).join(', ')}" if missing.any?

    check_space!(out, segs, height)
    cache = File.join(out, '.segmenty')
    FileUtils.mkdir_p(cache)
    files = segs.each_with_index.to_h do |seg, i|
      f = File.join(cache, "#{key(seg, height)}.mov")
      puts "[#{i + 1}/#{segs.size}] #{File.basename(seg.src)} #{Otazky.fmt(seg.tin)}–#{Otazky.fmt(seg.tout)}"
      render_seg(seg, f, height) unless File.exist?(f)
      [seg, f]
    end
    seqs.each do |s|
      dir = File.join(out, *s[:folder])
      assemble(s[:segs].map { files[_1] }, File.join(dir, "#{s[:name]}.mp4"))
      next unless s[:parts]

      s[:segs].each_with_index do |seg, i|
        assemble([files[seg]], File.join(dir, format('%s – %02d %s.mp4', s[:name], i + 1, File.basename(seg.src, '.*'))))
      end
    end
    FileUtils.rm_rf(cache)
    segs.size
  end

  def main(argv)
    opts = {}
    OptionParser.new do |o|
      o.on('--lut FILE') { |v| opts[:lut] = File.expand_path(v) }
      o.on('--out DIR') { |v| opts[:out] = File.expand_path(v) }
      o.on('--maybe') { opts[:maybe] = true }
      o.on('--vyska N', Integer) { |v| opts[:vyska] = v }
    end.parse!(argv)
    raise ArgumentError, 'chybí --lut nebo --out' unless opts[:lut] && opts[:out]
    raise ArgumentError, "LUT #{opts[:lut]} neexistuje" unless File.exist?(opts[:lut])
    raise ArgumentError, 'zadej složku střihu' if argv.empty?

    days = argv.map { |a| a.include?('=') ? a.split('=', 2) : [nil, a] }
    seqs = plan(days.map { |l, d| [l, File.expand_path(d)] }, opts[:lut], maybe: opts[:maybe])
    spawn('caffeinate', '-i', '-w', Process.pid.to_s)
    n = render(seqs, opts[:out], opts[:vyska])
    msg = "Render hotový: #{seqs.size} sekvencí z #{n} klipů"
    system('osascript', '-e', "display notification \"#{msg}\" with title \"ButterCut\"")
    puts "#{msg} → #{opts[:out]}"
    0
  rescue ArgumentError, KeyError, RuntimeError, Errno::ENOENT, OptionParser::ParseError => e
    warn "render: #{e.message}"
    1
  end
end

exit Render.main(ARGV) if $PROGRAM_NAME == __FILE__
