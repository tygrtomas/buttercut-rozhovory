# Run: bundle exec rspec skills/user-otazky/render_spec.rb
require 'tmpdir'
require_relative 'render'

RSpec.describe Render do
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

  def identity_lut(path)
    File.write(path, "LUT_3D_SIZE 2\n" + [0, 1].product([0, 1], [0, 1]).map { |b, g, r| "#{r} #{g} #{b}\n" }.join)
    path
  end

  it 'lays out sections, per-answer files, day labels and per-clip LUTs' do
    Dir.mktmpdir do |t|
      lut = identity_lut("#{t}/slog3_clean.cube")
      FileUtils.mkdir_p("#{t}/klipy")
      own = identity_lut("#{t}/klipy/C0001.cube")
      dir = cut_dir("#{t}/cut", '/Volumes/P7/Den 1/C0001.MP4', [
        ['00_hruby_strih', '00 Hrubý střih', [%w[00:00:01 00:00:02], %w[00:00:03 00:00:04]]],
        ['q01_keep', '02 Otázky/Q01 – Školení/Q01 Odpovědi', [%w[00:00:01 00:00:02], %w[00:00:03 00:00:04]]],
        ['q01_maybe', '02 Otázky/Q01 – Školení/Q01 Možná', [%w[00:00:05 00:00:06]]],
        ['03_outro', '03 Outro/Outro', [%w[00:00:07 00:00:08]]]
      ])
      seqs = Render.plan([['Den 1', dir]], lut)
      expect(seqs.map { |s| [s[:folder], s[:name], s[:parts]] }).to eq([
        [[], '00 Hrubý střih – Den 1', false],
        [['03 Outro'], 'Outro – Den 1', false],
        [['02 Otázky', 'Q01 – Školení'], 'Q01 Odpovědi – Den 1', true]
      ])
      expect(seqs.last[:segs].first.src).to eq('/Volumes/P7/Den 1/C0001.MP4')
      expect(seqs.last[:segs].first.lut).to eq(own)
      expect(Render.plan([[nil, dir]], lut, maybe: true).map { |s| s[:name] }).to include('Q01 Možná')
    end
  end

  it 'renders graded MP4s that play for the cut length', :ffmpeg do
    Dir.mktmpdir do |t|
      src = "#{t}/C4805 test.mov"
      Render.run('-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=50:duration=6', '-f', 'lavfi', '-i', 'sine=d=6',
                 '-pix_fmt', 'yuv422p10le', '-c:v', 'prores_ks', '-c:a', 'pcm_s16be', src)
      lut = identity_lut("#{t}/lut.cube")
      dir = cut_dir("#{t}/cut", src, [['q01_keep', '02 Otázky/Q01 – A/Q01 Odpovědi', [%w[00:00:01 00:00:02.5], %w[00:00:04 00:00:05]]]])
      expect(Render.main(['--lut', lut, '--out', "#{t}/out", '--vyska', '240', dir])).to eq(0)

      q = "#{t}/out/02 Otázky/Q01 – A"
      expect(Dir.children(q).sort).to eq(['Q01 Odpovědi – 01 C4805 test.mp4', 'Q01 Odpovědi – 02 C4805 test.mp4', 'Q01 Odpovědi.mp4'])
      probe = Open3.capture2(MediaTools.ffprobe, '-v', 'error', '-show_entries', 'format=duration:stream=codec_name,height,color_primaries',
                             '-of', 'compact', "#{q}/Q01 Odpovědi.mp4").first
      expect(probe).to include('h264', 'height=240', 'color_primaries=bt709', 'aac')
      expect(probe[/duration=([\d.]+)/, 1].to_f).to be_within(0.1).of(2.5)
      expect(File.exist?("#{t}/out/.segmenty")).to be(false)
    end
  end

  it 'stops before rendering when footage is missing' do
    Dir.mktmpdir do |t|
      dir = cut_dir("#{t}/cut", '/Volumes/NENI/C1.MP4', [['q01_keep', '02 Otázky/Q01 – A/Q01 Odpovědi', [%w[00:00:01 00:00:02]]]])
      expect { expect(Render.main(['--lut', identity_lut("#{t}/l.cube"), '--out', "#{t}/out", dir])).to eq(1) }
        .to output(/chybí záběry.*C1.MP4/).to_stderr
    end
  end
end
