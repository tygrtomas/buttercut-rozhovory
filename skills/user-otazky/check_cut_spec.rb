# Run: bundle exec rspec skills/user-otazky/check_cut_spec.rb
require 'tmpdir'
require_relative 'check_cut'

RSpec.describe Kontrola do
  W = Otazky::Word
  let(:words) { [W.new(1.0, 1.5, 'Dobrý', 0), W.new(1.6, 2.4, 'den.', 0), W.new(3.0, 3.8, 'Kolegom', 1)] }
  let(:good) { { 'source_file' => 'A.MP4', 'in_point' => '00:00:00.80', 'out_point' => '00:00:02.70', 'dialogue' => 'Dobrý den.' } }

  it 'passes a clean clip' do
    expect(Kontrola.clip_problems('q01_keep', good, words)).to eq([])
  end

  it 'flags a word cut in half at the out point' do
    clip = good.merge('out_point' => '00:00:03.40', 'dialogue' => 'Dobrý den. Kolegom.')
    expect(Kontrola.clip_problems('q01_keep', clip, words).first).to include('[CHYBA]', 'out', '„Kolegom“')
  end

  it 'warns about short clips and sentences cut mid-way' do
    clip = good.merge('in_point' => '00:00:01.55', 'out_point' => '00:00:02.50', 'dialogue' => 'den a')
    found = Kontrola.clip_problems('q01_keep', clip, words)
    expect(found.join).to include('krátké').and include('useknutá věta')
  end

  it 'finds the same take in two questions, ignoring the rough cut and maybes' do
    cuts = { '00_hruby_strih' => [good], 'q01_keep' => [good], 'q02_keep' => [good], 'q02_maybe' => [good] }
    expect(Kontrola.duplicates(cuts)).to eq(['[VAROVÁNÍ] A.MP4 00:00:00.80 je v q01_keep i q02_keep'])
  end

  it 'lists questions without a keep answer' do
    map = { 'otazky' => [{ 'cislo' => 1, 'tema' => 'AI', 'segmenty' => [{ 'hodnoceni' => 'maybe' }] },
                         { 'cislo' => 2, 'tema' => 'Copilot', 'segmenty' => [{ 'hodnoceni' => 'keep' }] }] }
    expect(Kontrola.missing_answers(map)).to eq(['[VAROVÁNÍ] Q01 (AI) nemá žádnou keep odpověď'])
  end

  it 'points to a spoken outro when the outro bin is empty' do
    Dir.mktmpdir do |d|
      File.write(File.join(d, 'C1.json'), '{"segments":[{"text":"Have AI nice day!"}]}')
      File.write(File.join(d, 'C2.json'), '{"segments":[{"text":"Ahoj"}]}')
      expect(Kontrola.outro_hint({}, d)).to eq(['[VAROVÁNÍ] outro chybí, ale „nice day“ zní v: C1'])
      expect(Kontrola.outro_hint({ '03_outro' => [] }, d)).to eq([])
    end
  end
end
