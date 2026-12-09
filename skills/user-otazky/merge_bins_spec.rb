# Run: bundle exec rspec skills/user-otazky/merge_bins_spec.rb
require 'tmpdir'
require 'nokogiri'
require_relative 'merge_bins'

RSpec.describe MergeBins do
  # Minimal stand-in for a ButterCut Premiere export: one sequence, a file
  # defined once and stubbed after, clipitems linked through linkclipref.
  def butter_xml(name)
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE xmeml>
      <xmeml version="5">
        <sequence id="sequence-#{name}">
          <uuid>#{name}-uuid</uuid>
          <name>#{name}</name>
          <media>
            <video><track>
              <clipitem id="clipitem-1"><name>C4805</name>
                <file id="file-1"><name>C4805.MP4</name><pathurl>file:///x/C4805.MP4</pathurl></file>
                <link><linkclipref>clipitem-1</linkclipref></link>
                <link><linkclipref>clipitem-2</linkclipref></link>
              </clipitem>
            </track></video>
            <audio><track>
              <clipitem id="clipitem-2"><name>C4805</name>
                <file id="file-1"/>
                <link><linkclipref>clipitem-1</linkclipref></link>
                <link><linkclipref>clipitem-2</linkclipref></link>
              </clipitem>
            </track></audio>
          </media>
        </sequence>
      </xmeml>
    XML
  end

  around do |ex|
    Dir.mktmpdir do |dir|
      @dir = dir
      ex.run
    end
  end

  def write(name)
    path = File.join(@dir, "#{name}.xml")
    File.write(path, butter_xml(name))
    path
  end

  let(:merged) do
    doc = MergeBins.merge([
      ['00 Hrubý střih', write('rough')],
      ['01 Intro/Intro', write('intro')],
      ['02 Otázky/Otázka 01 – Začátky', write('q1')],
      ['02 Otázky/Otázka 02 – AI', write('q2')]
    ])
    Nokogiri::XML(doc.to_xml)
  end

  it 'produces a single xmeml v5 root' do
    expect(merged.root.name).to eq('xmeml')
    expect(merged.root['version']).to eq('5')
  end

  it 'puts a sequence without a bin path at the top level, named by its leaf' do
    top = merged.xpath('/xmeml/sequence')
    expect(top.size).to eq(1)
    expect(top.first.at_xpath('name').text).to eq('00 Hrubý střih')
  end

  it 'nests sequences into bins in the given order and shares parent bins' do
    expect(merged.xpath('/xmeml/bin/name').map(&:text)).to eq(['01 Intro', '02 Otázky'])
    q_names = merged.xpath("/xmeml/bin[name='02 Otázky']/children/sequence/name").map(&:text)
    expect(q_names).to eq(['Otázka 01 – Začátky', 'Otázka 02 – AI'])
  end

  it 'makes every id attribute unique across merged sequences' do
    ids = merged.xpath('//*[@id]').map { |n| n['id'] }
    # file stubs repeat their definition's id on purpose — count definitions only
    defs = merged.xpath('//*[@id][not(self::file) or count(*) > 0]').map { |n| n['id'] }
    expect(defs.uniq.size).to eq(defs.size)
    expect(ids).to all(match(/\As\d+-/))
  end

  it 'keeps every linkclipref pointing at a clipitem in the same sequence' do
    merged.xpath('//sequence').each do |seq|
      clip_ids = seq.xpath('.//clipitem/@id').map(&:value)
      refs = seq.xpath('.//linkclipref').map(&:text)
      expect(refs).not_to be_empty
      expect(refs - clip_ids).to be_empty
    end
  end

  it 'keeps file stubs resolvable to a definition in the same sequence' do
    merged.xpath('//sequence').each do |seq|
      defined = seq.xpath('.//file[count(*) > 0]/@id').map(&:value)
      stubs = seq.xpath('.//file[count(*) = 0]/@id').map(&:value)
      expect(stubs - defined).to be_empty
    end
  end

  it 'raises a clear error when an input has no sequence' do
    bad = File.join(@dir, 'bad.xml')
    File.write(bad, '<xmeml version="5"></xmeml>')
    expect { MergeBins.merge([['X', bad]]) }.to raise_error(ArgumentError, /bad\.xml/)
  end
end
