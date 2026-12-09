#!/usr/bin/env ruby
# frozen_string_literal: true

# Spojí hotové střihy z více dnů (každý den svoje složka z build_cuts.rb) do
# jednoho XML: stejná otázka = jeden bin, v něm sekvence „Q01 Odpovědi – Den 1“,
# „Q01 Odpovědi – Den 2“…
#
#   ruby skills/user-otazky/spoj_dny.rb --out exporty/projekt_spojeno.xml \
#     "Den 1=libraries/projekt-den1/cuts/otazky_<čas>" \
#     "Den 2=rozhovory/projekty/projekt/den2" \
#     [--prepis "/Volumes/BRATR/=/Volumes/P7/"]
#
# --prepis přepíše začátek cesty k záběrům (když se záběry dne přestěhovaly
# na jiný disk). Jde zadat víckrát.

# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'erb'
require 'optparse'
require 'uri'
require 'yaml'
require_relative 'merge_bins'

module SpojDny
  module_function

  # build_cuts file order: rough cut, intro, questions, outro.
  def rank(stem) = stem.sub(/\Aq/, '02_q')

  def day_label_bin(bin, label)
    parts = bin.split('/')
    return "#{bin}/#{bin.sub(/\A\d+\s*/, '')} – #{label}" if parts.size == 1

    (parts[0..-2] + ["#{parts[-1]} – #{label}"]).join('/')
  end

  # days: [[label, dir]] → [[bin_path, xml_path]] grouped by sequence, days side by side.
  def entries(days)
    seqs = days.each_with_index.flat_map do |(label, dir), day|
      Dir.glob(File.join(dir, '*.yaml')).map do |yaml|
        stem = File.basename(yaml, '.yaml')
        xml = File.join(dir, "#{stem}.xml")
        raise ArgumentError, "#{label}: chybí #{xml}" unless File.exist?(xml)

        { stem: stem, day: day, label: label, bin: YAML.safe_load_file(yaml).fetch('description'), xml: xml }
      end
    end
    raise ArgumentError, 've složkách nejsou žádné sekvence (*.yaml)' if seqs.empty?

    # The first day that has a sequence names its bin, so Q01 lands in one bin
    # even if the theme was worded differently on day 2.
    bins = seqs.sort_by { |s| s[:day] }.each_with_object({}) { |s, h| h[s[:stem]] ||= s[:bin] }
    seqs.sort_by { |s| [rank(s[:stem]), s[:day]] }
        .map { |s| [day_label_bin(bins[s[:stem]], s[:label]), s[:xml]] }
  end

  def rewrite_paths!(doc, rules)
    doc.xpath('//pathurl').each do |node|
      path = URI::DEFAULT_PARSER.unescape(node.text.delete_prefix('file://'))
      rule = rules.find { |o, _| path.start_with?(o) } or next
      old, new = rule
      node.content = 'file://' + (new + path.delete_prefix(old)).split('/', -1).map { |s| ERB::Util.url_encode(s) }.join('/')
    end
  end

  def main(argv)
    opts = { prepis: [] }
    OptionParser.new do |o|
      o.banner = 'Usage: spoj_dny.rb --out OUT.xml "Den 1=složka" "Den 2=složka" [--prepis STARÁ=NOVÁ]'
      o.on('--out PATH') { |v| opts[:out] = v }
      o.on('--prepis RULE') { |v| opts[:prepis] << v.split('=', 2) }
    end.parse!(argv)
    abort 'spoj_dny: chybí --out' unless opts[:out]
    days = argv.map { |a| a.split('=', 2) }
    abort 'spoj_dny: zadej aspoň jeden den jako "Den 1=složka"' if days.empty? || days.any? { |d| d.size != 2 }

    list = entries(days)
    doc = MergeBins.merge(list)
    rewrite_paths!(doc, opts[:prepis])
    File.write(opts[:out], doc.to_xml(indent: 2))
    questions = list.map(&:first).grep(%r{\A02 Otázky/}).map { |b| b.split('/')[1] }.uniq.size
    puts "#{opts[:out]}: #{list.size} sekvencí z #{days.size} dnů, #{questions} otázek"
    0
  rescue ArgumentError, KeyError, Errno::ENOENT, Nokogiri::XML::SyntaxError => e
    warn "spoj_dny: #{e.message}"
    1
  end
end

exit SpojDny.main(ARGV) if $PROGRAM_NAME == __FILE__
