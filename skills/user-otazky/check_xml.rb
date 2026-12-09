#!/usr/bin/env ruby
# QA for a merged Premiere XML: unique ids (file stubs excepted), linkclipref
# targets present per sequence. Exit 0 = OK, 1 = problems (listed on stdout).
#   ruby skills/user-otazky/check_xml.rb libraries/<lib>/cuts/otazky_<ts>/<lib>_otazky.xml
# Shells without LANG read files and arguments as ASCII.
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
require 'nokogiri'

doc = Nokogiri::XML(File.read(ARGV.fetch(0))) { |c| c.strict }
problems = []
defs = doc.xpath('//*[@id][not(self::file) or count(*) > 0]').map { |n| n['id'] }
dups = defs.tally.select { |_, n| n > 1 }.keys
problems << "duplicitní id: #{dups.join(', ')}" unless dups.empty?
doc.xpath('//sequence').each do |seq|
  name = seq.at_xpath('name')&.text
  ids = seq.xpath('.//clipitem/@id').map(&:value)
  bad = seq.xpath('.//linkclipref').map(&:text) - ids
  problems << "#{name}: neplatné linkclipref #{bad.join(', ')}" unless bad.empty?
  problems << "#{name}: prázdná sekvence" if ids.empty?
  puts "#{name}: #{ids.size} clipitemů"
end
if problems.empty?
  puts 'XML OK'
else
  puts problems
  exit 1
end
