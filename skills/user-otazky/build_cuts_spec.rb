# Run: bundle exec rspec skills/user-otazky/build_cuts_spec.rb
require_relative 'build_cuts'

RSpec.describe Otazky do
  W = Struct.new(:start, :end, :word)
  W2 = Struct.new(:start, :end, :word, :seg)
  # "Ahoj (1.00–1.30) jak (1.35–1.80) … se (3.00–3.40) máš (3.42–3.90)"
  let(:words) do
    [W.new(1.0, 1.3, 'Ahoj'), W.new(1.35, 1.8, 'jak'), W.new(3.0, 3.4, 'se'), W.new(3.42, 3.9, 'máš')]
  end

  describe '.parse_time' do
    it 'accepts seconds, MM:SS.ss and HH:MM:SS.ss' do
      expect(Otazky.parse_time(6.5)).to eq(6.5)
      expect(Otazky.parse_time('01:02.5')).to eq(62.5)
      expect(Otazky.parse_time('00:01:02.50')).to eq(62.5)
    end

    it 'rejects garbage' do
      expect { Otazky.parse_time('soon') }.to raise_error(ArgumentError)
    end
  end

  describe '.snap' do
    it 'never starts inside a word: an in-point mid-word moves before that word' do
      i, o, text = Otazky.snap(1.5, 1.8, words)
      expect(i).to be <= 1.35
      expect(i).to be >= (1.3 + 1.35) / 2 # stops halfway to the previous word
      expect(o).to be >= 1.8
      expect(text).to eq('jak')
    end

    it 'adds handles but never reaches into the neighbouring word' do
      i, o, = Otazky.snap(1.0, 1.8, words)
      expect(i).to be_within(0.011).of(0.8)          # 0.20 s pre-roll
      expect(o).to be_within(0.011).of(2.1)          # 0.30 s post-roll, gap to 3.0 is big
      _, o2, = Otazky.snap(3.0, 3.4, words)
      expect(o2).to be <= 3.42                        # 'máš' starts at 3.42 — stop before it
    end

    it 'keeps a segment with no words as given, clamped to the clip' do
      expect(Otazky.snap(-1, 0.5, words, duration: 10)[0..1]).to eq([0.0, 0.5])
      expect(Otazky.snap(9.5, 12, words, duration: 10)[0..1]).to eq([9.5, 10.0])
    end

    it 'extends to the whole sentence when the cut lands within 3 words of its edges' do
      sentence = [W2.new(1.0, 1.2, 'Tento', 0), W2.new(1.25, 1.5, 'rok', 0), W2.new(1.55, 1.9, 'sme', 0),
                  W2.new(1.95, 2.3, 'v', 0), W2.new(2.35, 2.9, 'firme', 0), W2.new(4.0, 4.4, 'Další', 1)]
      i, o, text = Otazky.snap(1.3, 2.5, sentence)
      expect(text).to eq('Tento rok sme v firme')
      expect(i).to be <= 1.0
      expect(o).to be >= 2.9
    end

    it 'does not pull in the next sentence' do
      sentence = [W2.new(1.0, 1.2, 'A', 0), W2.new(1.3, 1.6, 'B', 0), W2.new(3.0, 3.3, 'C', 1)]
      _, o, text = Otazky.snap(1.0, 1.6, sentence)
      expect(text).to eq('A B')
      expect(o).to be < 3.0
    end

    it 'raises when out is not after in' do
      expect { Otazky.snap(2.0, 2.0, words) }.to raise_error(ArgumentError, /out/)
    end
  end

  describe '.plan' do
    let(:map) do
      {
        'intro' => [{ 'source_file' => 'A.MP4', 'in' => 1, 'out' => 2, 'hodnoceni' => 'keep' }],
        'otazky' => [
          { 'cislo' => 2, 'tema' => 'AI / Copilot', 'segmenty' => [
            { 'source_file' => 'B.MP4', 'in' => 1, 'out' => 2, 'hodnoceni' => 'keep' },
            { 'source_file' => 'B.MP4', 'in' => 5, 'out' => 6, 'hodnoceni' => 'drop' }
          ] },
          { 'cislo' => 1, 'tema' => 'Začátky', 'segmenty' => [
            { 'source_file' => 'C.MP4', 'in' => 1, 'out' => 2, 'hodnoceni' => 'maybe' },
            { 'source_file' => 'C.MP4', 'in' => 3, 'out' => 4, 'hodnoceni' => 'keep' }
          ] }
        ],
        'outro' => []
      }
    end
    let(:plan) { Otazky.plan(map, words_for: ->(_) { [] }, durations: {}) }

    it 'orders the rough cut intro → questions by number → outro, keeps only' do
      rough = plan.find { |s| s[:file] == '00_hruby_strih' }
      expect(rough[:bin]).to eq('00 Hrubý střih')
      expect(rough[:clips].map { |c| c['source_file'] }).to eq(%w[A.MP4 C.MP4 B.MP4])
    end

    it 'gives each question its own bin with answers and a separate maybe sequence' do
      bins = plan.map { |s| s[:bin] }
      expect(bins).to include('02 Otázky/Q01 – Začátky/Q01 Odpovědi', '02 Otázky/Q01 – Začátky/Q01 Možná',
                              '02 Otázky/Q02 – AI - Copilot/Q02 Odpovědi')
    end

    it 'never exports drops and skips empty sequences' do
      all = plan.flat_map { |s| s[:clips] }.map { |c| c['in_point'] }
      expect(all).not_to include('00:00:05.00')
      expect(plan.map { |s| s[:file] }).not_to include('03_outro', 'q02_maybe')
    end

    it 'writes ButterCut cut-yaml clip fields' do
      clip = plan.first[:clips].first
      expect(clip.keys).to include('source_file', 'in_point', 'out_point', 'dialogue', 'visual_description')
      expect(clip['in_point']).to match(/\A\d\d:\d\d:\d\d\.\d\d\z/)
    end
  end
end
