#!/usr/bin/env ruby
# Merges several ButterCut Premiere exports (one sequence each) into a single
# FCP7 xmeml file whose sequences sit in Premiere bins, so one import gives the
# editor the whole Intro / Otázky / Outro folder structure.
#
#   ruby skills/user-otazky/merge_bins.rb --out OUT.xml \
#     --bin "00 Hrubý střih=rough.xml" \
#     --bin "01 Intro/Intro=intro.xml" \
#     --bin "02 Otázky/Otázka 01 – Začátky=q01.xml" \
#     --bin "03 Outro/Outro=outro.xml"
#
# Left of "=" is the bin path; "/" nests bins and the last part names the
# sequence. No "/" means the sequence lands at the top level. Order is kept.
# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'nokogiri'
require 'optparse'

module MergeBins
  module_function

  # entries: [[bin_path, xml_path], ...] → Nokogiri::XML::Document
  def merge(entries)
    out = Nokogiri::XML::Document.new
    out.encoding = 'UTF-8'
    out.create_internal_subset('xmeml', nil, nil)
    root = out.add_child(out.create_element('xmeml', version: '5'))
    bins = {}

    entries.each_with_index do |(bin_path, xml_path), index|
      parts = bin_path.split('/').map(&:strip).reject(&:empty?)
      raise ArgumentError, "empty bin path for #{xml_path}" if parts.empty?

      sequence = load_sequence(xml_path)
      prefix_ids(sequence, "s#{index + 1}-")
      rename(sequence, parts.last)
      parent = parts[0..-2].reduce([root, []]) do |(node, path), name|
        path += [name]
        bins[path] ||= append_bin(out, node, name)
        [bins[path], path]
      end.first
      target = parent == root ? root : parent.at_xpath('children')
      target.add_child(sequence)
    end
    out
  end

  def load_sequence(xml_path)
    doc = Nokogiri::XML(File.read(xml_path)) { |c| c.strict.noblanks }
    sequence = doc.at_xpath('/xmeml/sequence')
    raise ArgumentError, "#{xml_path}: no <sequence> under <xmeml>" unless sequence

    sequence.unlink
  end

  # Every id and every linkclipref gets the same per-sequence prefix, so the
  # same source clip in two questions can't collide when Premiere resolves ids.
  def prefix_ids(sequence, prefix)
    ([sequence] + sequence.xpath('.//*[@id]').to_a).each { |n| n['id'] = prefix + n['id'] if n['id'] }
    sequence.xpath('.//linkclipref').each { |n| n.content = prefix + n.text }
  end

  def rename(sequence, name)
    node = sequence.at_xpath('name') || sequence.add_child(Nokogiri::XML::Node.new('name', sequence.document))
    node.content = name
  end

  def append_bin(doc, parent, name)
    container = parent.name == 'xmeml' ? parent : parent.at_xpath('children')
    bin = container.add_child(doc.create_element('bin'))
    bin.add_child(doc.create_element('name', name))
    bin.add_child(doc.create_element('children'))
    bin
  end

  def parse_args(argv)
    opts = { bins: [] }
    OptionParser.new do |o|
      o.banner = 'Usage: merge_bins.rb --out OUT.xml --bin "Bin/Sekvence=file.xml" [...]'
      o.on('--out PATH') { |v| opts[:out] = v }
      o.on('--bin SPEC') do |v|
        bin_path, file = v.split('=', 2)
        raise OptionParser::InvalidArgument, v unless file && !file.empty?

        opts[:bins] << [bin_path, file]
      end
    end.parse!(argv)
    raise OptionParser::MissingArgument, '--out' unless opts[:out]
    raise OptionParser::MissingArgument, '--bin' if opts[:bins].empty?

    opts
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    opts = MergeBins.parse_args(ARGV)
    doc = MergeBins.merge(opts[:bins])
    File.write(opts[:out], doc.to_xml(indent: 2))
    puts "#{opts[:out]}: #{opts[:bins].size} sekvencí v binech"
  rescue OptionParser::ParseError, ArgumentError, Errno::ENOENT, Nokogiri::XML::SyntaxError => e
    warn "merge_bins: #{e.message}"
    exit 1
  end
end
