# Run: bundle exec rspec skills/user-nahrani/nocni_spec.rb
require_relative 'nocni'

RSpec.describe Nocni do
  let(:segments) do
    [{ 'start' => 6.08, 'end' => 7.78, 'text' => ' V firme radi posúvame veci dopredu.' },
     { 'start' => 68.2, 'end' => 70.0, 'text' => 'Ani AI nie je výnimkou.' }]
  end

  it 'writes one timed line per sentence' do
    expect(Nocni.segment_lines(segments)).to eq(
      ['[00:06.1–00:07.8] V firme radi posúvame veci dopredu.', '[01:08.2–01:10.0] Ani AI nie je výnimkou.']
    )
  end

  it 'summarises a spoken clip from its transcript' do
    text = Nocni.quick_summary('C4805.MP4', '00:01:12', segments)
    expect(text).to start_with("# C4805.MP4\n\n**Duration:** 00:01:12")
    expect(text).to include('11 slov, řeč 00:06.1–01:10.0')
    expect(text).to include('V firme radi posúvame veci dopredu. Ani AI nie je výnimkou.')
  end

  it 'shortens a long answer to its start and end' do
    long = [{ 'start' => 0.0, 'end' => 60.0, 'text' => (1..200).map { |i| "w#{i}" }.join(' ') }]
    text = Nocni.quick_summary('C1.MP4', '00:01:00', long)
    expect(text).to include('w1 ').and include(' … ').and include('w200')
    expect(text).not_to include('w100 ')
  end

  it 'marks a clip without speech as B-roll' do
    expect(Nocni.quick_summary('C2.MP4', '00:00:09', [])).to include('bez řeči')
  end
end
