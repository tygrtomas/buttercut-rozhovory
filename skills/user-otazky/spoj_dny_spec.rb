# Run: bundle exec rspec skills/user-otazky/spoj_dny_spec.rb
require 'tmpdir'
require_relative 'spoj_dny'

RSpec.describe SpojDny do
  def seq_xml(path)
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE xmeml>
      <xmeml version="5"><sequence id="seq"><name>x</name><media><video><track>
        <clipitem id="c1"><file id="f1"><pathurl>file://#{path}</pathurl></file></clipitem>
      </track></video></media></sequence></xmeml>
    XML
  end

  def day(dir, seqs)
    FileUtils.mkdir_p(dir)
    seqs.each do |stem, bin, path|
      File.write(File.join(dir, "#{stem}.yaml"), { 'description' => bin, 'clips' => [] }.to_yaml)
      File.write(File.join(dir, "#{stem}.xml"), seq_xml(path))
    end
    dir
  end

  it 'puts both days of one question into one bin, rough cuts side by side' do
    Dir.mktmpdir do |t|
      d1 = day("#{t}/d1", [['00_hruby_strih', '00 Hrubý střih', '/Volumes/P7/a.MP4'],
                           ['q01_keep', '02 Otázky/Q01 – Copilot/Q01 Odpovědi', '/Volumes/P7/a.MP4'],
                           ['03_outro', '03 Outro/Outro', '/Volumes/P7/a.MP4']])
      d2 = day("#{t}/d2", [['00_hruby_strih', '00 Hrubý střih', '/Volumes/B/b.MP4'],
                           ['q01_keep', '02 Otázky/Q01 – Copilot pro všechny/Q01 Odpovědi', '/Volumes/B/b.MP4'],
                           ['q02_keep', '02 Otázky/Q02 – Školení/Q02 Odpovědi', '/Volumes/B/b.MP4']])
      expect(SpojDny.entries([['Den 1', d1], ['Den 2', d2]]).map(&:first)).to eq([
        '00 Hrubý střih/Hrubý střih – Den 1',
        '00 Hrubý střih/Hrubý střih – Den 2',
        '02 Otázky/Q01 – Copilot/Q01 Odpovědi – Den 1',
        '02 Otázky/Q01 – Copilot/Q01 Odpovědi – Den 2',
        '02 Otázky/Q02 – Školení/Q02 Odpovědi – Den 2',
        '03 Outro/Outro – Den 1'
      ])
    end
  end

  it 'moves one day to another disk, keeping the URL encoding' do
    Dir.mktmpdir do |t|
      d2 = day("#{t}/d2", [['q01_keep', '02 Otázky/Q01 – A/Q01 Odpovědi', '/Volumes/B/Den%202/b.MP4']])
      out = "#{t}/out.xml"
      expect(SpojDny.main(['--out', out, '--prepis', '/Volumes/B/=/Volumes/P7/Bratr/', "Den 2=#{d2}"])).to eq(0)
      expect(File.read(out)).to include('<pathurl>file:///Volumes/P7/Bratr/Den%202/b.MP4</pathurl>')
    end
  end

  it 'fails clearly on an empty folder' do
    Dir.mktmpdir do |t|
      expect { expect(SpojDny.main(['--out', "#{t}/o.xml", "Den 1=#{t}"])).to eq(1) }
        .to output(/žádné sekvence/).to_stderr
    end
  end
end
