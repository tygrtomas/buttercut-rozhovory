#!/usr/bin/env ruby
# frozen_string_literal: true

# Pošta a předávka mezi Macy přes GitHub issue v repu rozhovory/.
# Funguje i mezi dvěma různými účty Claude (SendMessage to neumí).
#
#   koordinace.rb zaloz  <projekt>                       koordinátor: složka projektu + issue
#   koordinace.rb posli  <projekt> <od> <komu> "text"    komu: koordinator | den1 | den2 | vsichni
#   koordinace.rb nove   <projekt> <já>                  nepřečtené zprávy pro mě
#   koordinace.rb cekej  <projekt> <já>                  čeká (na pozadí), až nějaká přijde
#   koordinace.rb predej <projekt> <den> <složka střihu> pošle hotový střih do repa

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'fileutils'
require 'json'
require 'open3'
require 'time'
require 'yaml'

module Koordinace
  module_function

  OVERLAY = File.expand_path('../..', File.realpath(__dir__))
  ROLE = /\A(koordinator|den\d|vsichni)\z/
  HEAD = /\A\*\*(\w+) → (\w+)\*\*\s*/
  PAUZA = 60

  def zprava(od, komu, text) = "**#{od} → #{komu}**\n\n#{text}"

  # Comments addressed to me (or everyone), newer than `seen`, not my own.
  def pro_me(comments, ja, seen)
    comments.filter_map do |c|
      m = c['body'].to_s.match(HEAD)
      next unless m && c['id'] > seen && m[1] != ja && [ja, 'vsichni'].include?(m[2])

      { id: c['id'], od: m[1], cas: Time.parse(c['created_at']).localtime.strftime('%Y-%m-%d %H:%M'), text: c['body'].sub(HEAD, '') }
    end
  end

  # Only sequences (yaml + its xml) and the storyboard: no transcripts, no footage.
  def kopiruj_strih(src, dest)
    FileUtils.rm_rf(dest)
    FileUtils.mkdir_p(dest)
    yamls = Dir.glob(File.join(src, '*.yaml')).select { |y| File.exist?(y.sub(/\.yaml\z/, '.xml')) }
    raise ArgumentError, "#{src}: žádné sekvence (*.yaml + *.xml)" if yamls.empty?

    files = yamls.flat_map { |y| [y, y.sub(/\.yaml\z/, '.xml')] } + Dir.glob(File.join(src, 'report.md'))
    FileUtils.cp(files, dest)
    yamls.size
  end

  def sh!(*cmd)
    out, st = Open3.capture2e(*cmd, chdir: OVERLAY)
    raise "#{cmd.first(3).join(' ')}: #{out.strip}" unless st.success?

    out
  end

  def projekt_dir(p) = File.join(OVERLAY, 'projekty', p)
  def issue(p) = YAML.safe_load_file(File.join(projekt_dir(p), 'projekt.yaml')).fetch('issue').to_s

  def comments(p)
    JSON.parse(sh!('gh', 'api', '--paginate', '--slurp', "repos/{owner}/{repo}/issues/#{issue(p)}/comments")).flatten
  end

  def nove(p, ja)
    state = File.join(OVERLAY, '.posta', "#{p}_#{ja}")
    seen = File.exist?(state) ? File.read(state).to_i : 0
    all = comments(p)
    FileUtils.mkdir_p(File.dirname(state))
    File.write(state, ([seen] + all.map { |c| c['id'] }).max.to_s)
    pro_me(all, ja, seen)
  end

  def cekej(p, ja)
    loop do
      begin
        found = nove(p, ja)
        return found if found.any?
      rescue RuntimeError => e # network hiccup: keep waiting
        warn e.message
      end
      sleep PAUZA
    end
  end

  def posli(p, od, komu, text)
    sh!('gh', 'issue', 'comment', issue(p), '--body', zprava(od, komu, text))
  end

  def git_push!(msg)
    sh!('git', 'add', '-A', 'projekty')
    sh!('git', 'commit', '-q', '-m', msg)
    sh!('git', 'pull', '-q', '--rebase')
    sh!('git', 'push', '-q')
  end

  def zaloz(p)
    dir = projekt_dir(p)
    raise ArgumentError, "projekt #{p} už existuje" if File.exist?(dir)

    url = sh!('gh', 'issue', 'create', '--title', "Koordinace: #{p}",
              '--body', "Zprávy mezi koordinátorem a dny projektu #{p}. Píší sem agenti přes koordinace.rb.").strip
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'projekt.yaml'), { 'projekt' => p, 'issue' => url[/\d+\z/].to_i }.to_yaml)
    File.write(File.join(dir, 'otazky.yaml'), File.read(File.join(__dir__, 'otazky_projektu.yaml')))
    git_push!("#{p}: nový projekt")
    url
  end

  def predej(p, den, src)
    n = kopiruj_strih(src, File.join(projekt_dir(p), den))
    git_push!("#{p}: předávka #{den}")
    posli(p, den, 'koordinator', "PŘEDÁNO: projekty/#{p}/#{den} (#{n} sekvencí)")
    n
  end

  def main(argv)
    cmd, p, *rest = argv
    abort File.read(__FILE__)[/^#   koordinace.*?\n\n/m] unless cmd && p && p.match?(/\A[\w-]+\z/)
    roles = { 'posli' => rest.first(2), 'nove' => rest.first(1), 'cekej' => rest.first(1), 'predej' => rest.first(1) }
    bad = roles.fetch(cmd, []).reject { |r| r.to_s.match?(ROLE) }
    abort "Neznámá role: #{bad.join(', ')} (koordinator | den1 | den2 | vsichni)" if bad.any?

    case cmd
    when 'zaloz' then puts "Projekt #{p}: #{zaloz(p)}"
    when 'posli' then posli(p, rest[0], rest[1], rest[2..].join(' ')) && puts('odesláno')
    when 'nove', 'cekej'
      msgs = cmd == 'nove' ? nove(p, rest[0]) : cekej(p, rest[0])
      puts(msgs.empty? ? 'nic nového' : msgs.map { |m| "[#{m[:cas]}] #{m[:od]}: #{m[:text]}" })
    when 'predej' then puts "Předáno: #{predej(p, rest[0], File.expand_path(rest[1].to_s))} sekvencí"
    else abort "Neznámý příkaz #{cmd}"
    end
    0
  rescue ArgumentError, KeyError, RuntimeError, Errno::ENOENT => e
    warn "koordinace: #{e.message}"
    1
  end
end

exit Koordinace.main(ARGV) if $PROGRAM_NAME == __FILE__
