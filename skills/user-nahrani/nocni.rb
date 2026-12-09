#!/usr/bin/env ruby
# frozen_string_literal: true

# Noční zpracování knihovny bez Clauda (šetří tokeny: nikdo nesleduje log po klipech).
#   ruby skills/user-nahrani/nocni.rb <lib>               přepisy → archy → segmenty → rychlé popisy → záloha
#   ruby skills/user-nahrani/nocni.rb <lib> --bez-popisu  popisy nechá na Claudovi
#   ruby skills/user-nahrani/nocni.rb <lib> --stav        jeden řádek stavu
# Konec ohlásí notifikací macOS. Exit 0 = vše hotovo, 1 = něco chybí (viz stav).

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'json'
require 'fileutils'
require 'rbconfig'

REPO_ROOT = File.realpath(__dir__).then { |d| d = File.dirname(d) until File.exist?(File.join(d, 'lib/buttercut/library.rb')) || d == '/'; d } unless defined?(REPO_ROOT)
require File.join(REPO_ROOT, 'lib/buttercut/library')

module Nocni
  module_function

  EXCERPT_HEAD = 60
  EXCERPT_TAIL = 30

  def mmss(t) = format('%02d:%04.1f', t.to_i / 60, t % 60)

  def segment_lines(segments)
    segments.map { |s| "[#{mmss(s['start'])}–#{mmss(s['end'])}] #{s['text'].strip}" }
  end

  def quick_summary(filename, duration, segments)
    head = "# #{filename}\n\n**Duration:** #{duration}\n\n"
    return "#{head}Automatický popis: bez řeči – záběr na střih (B-roll). Obraz viz kontaktní arch.\n" if segments.empty?

    words = segments.flat_map { |s| s['text'].split }
    excerpt = if words.size > EXCERPT_HEAD + EXCERPT_TAIL
                "#{words.first(EXCERPT_HEAD).join(' ')} … #{words.last(EXCERPT_TAIL).join(' ')}"
              else
                words.join(' ')
              end
    "#{head}Automatický popis z přepisu (#{words.size} slov, řeč " \
      "#{mmss(segments.first['start'])}–#{mmss(segments.last['end'])}).\n\n> #{excerpt}\n"
  end

  def segments_of(lib, filename)
    path = lib.field_path('transcript', filename)
    File.exist?(path) ? JSON.parse(File.read(path)).fetch('segments', []) : nil
  end

  # misc/segmenty/<klip>.txt: what Třídič reads instead of the word-level JSON.
  def write_segments(lib)
    dir = File.join(lib.dir, 'misc', 'segmenty')
    FileUtils.mkdir_p(dir)
    lib.media.each do |m|
      segs = segments_of(lib, m['filename']) or next
      head = "# #{m['filename']} | #{m['duration']}"
      File.write(File.join(dir, "#{Library.clip_key(m['filename'])}.txt"), [head, *segment_lines(segs)].join("\n") + "\n")
    end
  end

  # Only clips whose transcript is done; the rest wait for the next run.
  def quick_summaries!(lib)
    done = lib.pending('summary').filter_map do |rec|
      name = rec['filename']
      segs = segments_of(lib, name) or next
      File.write(lib.field_path('summary', name), quick_summary(name, rec['duration'], segs))
      name
    end
    lib.complete!('summary', done) if done.any?
  end

  def stav(lib)
    meds = lib.media
    count = ->(f) { meds.count { |m| !m[f].to_s.empty? } }
    "#{lib.name}: #{meds.size} klipů | přepisy #{count['transcript']} | " \
      "archy #{count['contact_sheet']} | popisy #{count['summary']} | připraveno: #{lib.ready? ? 'ano' : 'ne'}"
  end

  def run(*cmd) = system(RbConfig.ruby, *cmd)

  def notify(msg)
    system('osascript', '-e', "display notification #{msg.to_json} with title \"ButterCut – noční zpracování\"")
  end

  def main(argv)
    name = argv.shift or abort('Usage: nocni.rb <knihovna> [--bez-popisu | --stav]')
    Dir.chdir(REPO_ROOT)
    lib = Library.find(name)
    if argv.include?('--stav')
      puts stav(lib)
      return 0
    end

    awake = Process.spawn('caffeinate', '-i', '-w', Process.pid.to_s)
    missing = lib.verify_media['media'].reject { |m| m['status'] == 'ok' }
    unless missing.empty?
      notify("Chybí #{missing.size} záběrů – je SSD se záběry připojený?")
      warn "Chybí záběry: #{missing.map { |m| m['filename'] }.first(5).join(', ')}"
      return 1
    end

    # A failed batch is retried once; the jobs skip clips that are already done.
    run('lib/buttercut/process_footage.rb', 'transcripts', name) ||
      run('lib/buttercut/process_footage.rb', 'transcripts', name)
    run('lib/buttercut/process_footage.rb', 'contact-sheets', name)
    write_segments(lib)
    quick_summaries!(lib) unless argv.include?('--bez-popisu')
    run('lib/buttercut/backup_libraries.rb', '--library', name)

    msg = stav(lib)
    notify(msg)
    puts msg
    lib.ready? ? 0 : 1
  ensure
    Process.kill('TERM', awake) if awake
  end
end

exit Nocni.main(ARGV) if $PROGRAM_NAME == __FILE__
