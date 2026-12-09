# Run: bundle exec rspec skills/user-otazky/rozdel_spec.rb
require 'tmpdir'
require_relative 'rozdel'

RSpec.describe Rozdel do
  def cut_dir(dir, src, seqs)
    FileUtils.mkdir_p(dir)
    seqs.each do |stem, bin, clips|
      File.write(File.join(dir, "#{stem}.yaml"), {
        'description' => bin,
        'clips' => clips.map { |i, o| { 'source_file' => File.basename(src), 'in_point' => i, 'out_point' => o } }
      }.to_yaml)
      File.write(File.join(dir, "#{stem}.xml"),
                 "<xmeml><sequence><file><pathurl>file://#{src.gsub(' ', '%20')}</pathurl></file></sequence></xmeml>")
    end
    dir
  end

  it 'sorts every answer into its question folder, maybes included, rough cut left out' do
    Dir.mktmpdir do |t|
      dir = cut_dir("#{t}/cut", '/Volumes/P7/Den 1/C0001.MP4', [
        ['00_hruby_strih', '00 Hrubý střih', [%w[00:00:01 00:00:02]]],
        ['q01_keep', '02 Otázky/Q01 – Školení/Q01 Odpovědi', [%w[00:00:01 00:00:02], %w[00:01:13.5 00:01:20]]],
        ['q01_maybe', '02 Otázky/Q01 – Školení/Q01 Možná', [%w[00:00:05 00:00:06]]]
      ])
      clips = Rozdel.plan([['Den 1', dir]], '/out')
      expect(clips.map(&:out)).to eq([
        '/out/02 Otázky/Q01 – Školení/Q01 Odpovědi – Den 1 – 01 C0001 od 0m01s.mov',
        '/out/02 Otázky/Q01 – Školení/Q01 Odpovědi – Den 1 – 02 C0001 od 1m13s.mov',
        '/out/02 Otázky/Q01 – Školení/Q01 Možná – Den 1 – 01 C0001 od 0m05s.mov'
      ])
      expect(clips.first.src).to eq('/Volumes/P7/Den 1/C0001.MP4')
    end
  end

  it 'widens a cut to whole GOPs' do
    kfs = [0.0, 0.5, 1.0, 1.5]
    expect(Rozdel.gop_range(kfs, 0.7, 1.2, 2.0)).to eq([0.5, 1.5])
    expect(Rozdel.gop_range(kfs, 1.0, 1.5, 2.0)).to eq([1.0, 1.5])
    expect(Rozdel.gop_range(kfs, 1.6, 1.9, 2.0)).to eq([1.5, 2.0])
  end

  it 'cuts long-GOP footage without re-encoding into clean, playable clips' do
    Dir.mktmpdir do |t|
      src = "#{t}/C4805 test.mov"
      system(MediaTools.ffmpeg, '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=50:duration=4',
             '-f', 'lavfi', '-i', 'sine=d=4', '-c:v', 'libx264', '-g', '25', '-sc_threshold', '0', '-bf', '2',
             '-pix_fmt', 'yuv422p10le', '-c:a', 'pcm_s16be', src, exception: true)
      dir = cut_dir("#{t}/cut", src, [['q01_keep', '02 Otázky/Q01 – A/Q01 Odpovědi', [%w[00:00:01.1 00:00:02.3]]]])
      expect(Rozdel.main(['--out', "#{t}/out", dir])).to eq(0)

      clip = "#{t}/out/02 Otázky/Q01 – A/Q01 Odpovědi – 01 C4805 test od 0m01s.mov"
      probe = Open3.capture2(MediaTools.ffprobe, '-v', 'error', '-show_entries',
                             'format=duration:stream=codec_name,pix_fmt', '-of', 'compact', clip).first
      expect(probe).to include('codec_name=h264', 'yuv422p10le', 'pcm_s16be')
      expect(probe[/duration=([\d.]+)/, 1].to_f).to be_within(0.05).of(1.5) # 1.0 → 2.5 on the 0.5 s GOP grid
      expect(Open3.capture2e(MediaTools.ffmpeg, '-v', 'error', '-i', clip, '-f', 'null', '-').first).to eq('')
    end
  end

  it 'stops before cutting when footage is missing' do
    Dir.mktmpdir do |t|
      dir = cut_dir("#{t}/cut", '/Volumes/NENI/C1.MP4', [['q01_keep', '02 Otázky/Q01 – A/Q01 Odpovědi', [%w[00:00:01 00:00:02]]]])
      expect { expect(Rozdel.main(['--out', "#{t}/out", dir])).to eq(1) }.to output(/chybí záběry.*C1.MP4/).to_stderr
    end
  end
end
