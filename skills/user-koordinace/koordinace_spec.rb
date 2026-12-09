# Run: bundle exec rspec skills/user-koordinace/koordinace_spec.rb
require 'tmpdir'
require_relative 'koordinace'

RSpec.describe Koordinace do
  def c(id, body) = { 'id' => id, 'body' => body, 'created_at' => '2026-12-10T08:15:00Z' }

  it 'reads only new messages addressed to me or everyone, never my own' do
    comments = [
      c(1, Koordinace.zprava('koordinator', 'den2', 'stará')),
      c(2, Koordinace.zprava('koordinator', 'den2', "START: otázky\nhotové")),
      c(3, Koordinace.zprava('koordinator', 'den1', 'pro den 1')),
      c(4, Koordinace.zprava('den2', 'vsichni', 'moje vlastní')),
      c(5, Koordinace.zprava('koordinator', 'vsichni', 'pro všechny')),
      c(6, 'ruční komentář bez hlavičky')
    ]
    got = Koordinace.pro_me(comments, 'den2', 1)
    expect(got.map { |m| [m[:id], m[:od], m[:text]] }).to eq([[2, 'koordinator', "START: otázky\nhotové"],
                                                             [5, 'koordinator', 'pro všechny']])
    expect(got.first[:cas]).to eq(Time.utc(2026, 12, 10, 8, 15).localtime.strftime('%Y-%m-%d %H:%M'))
  end

  it 'hands over sequences and the storyboard only' do
    Dir.mktmpdir do |t|
      src = File.join(t, 'cut')
      FileUtils.mkdir_p(src)
      %w[q01_keep.yaml q01_keep.xml lonely.yaml report.md projekt_otazky.xml].each { |f| File.write(File.join(src, f), 'x') }
      dest = File.join(t, 'den2')
      FileUtils.mkdir_p(dest)
      File.write(File.join(dest, 'stary.yaml'), 'x')
      expect(Koordinace.kopiruj_strih(src, dest)).to eq(1)
      expect(Dir.children(dest).sort).to eq(%w[q01_keep.xml q01_keep.yaml report.md])
    end
  end

  it 'rejects an unknown role before touching GitHub' do
    expect { Koordinace.main(%w[posli projekt den2 bratr ahoj]) }.to raise_error(SystemExit).and output(/Neznámá role: bratr/).to_stderr
  end
end
