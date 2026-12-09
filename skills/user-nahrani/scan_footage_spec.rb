# Run: bundle exec rspec skills/user-nahrani/scan_footage_spec.rb
require 'tmpdir'
require 'rbconfig'
require_relative 'scan_footage'

RSpec.describe Nahrani do
  # Tiny real clips (160x90, 1 s) so ffprobe sees genuine streams.
  def make_clip(path, audio: true)
    FileUtils.mkdir_p(File.dirname(path))
    args = [MediaTools.ffmpeg, '-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc=size=160x90:rate=25:duration=1']
    args += ['-f', 'lavfi', '-i', 'sine=duration=1', '-shortest'] if audio
    args += ['-pix_fmt', 'yuv420p', path]
    system(*args) or raise "ffmpeg failed for #{path}"
    path
  end

  def touch(path, bytes = 'x')
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, bytes)
    path
  end

  around { |ex| Dir.mktmpdir('nahrani') { |d| @root = d; ex.run } }

  # Sony card layout copied onto the SSD: <karta>/PRIVATE/M4ROOT/{CLIP,SUB,THMBNL}
  def sony_card(name, clip: 'C0001')
    base = File.join(@root, name, 'PRIVATE', 'M4ROOT')
    make_clip(File.join(base, 'CLIP', "#{clip}.MP4"))
    touch(File.join(base, 'CLIP', "._#{clip}.MP4"))
    touch(File.join(base, 'CLIP', "#{clip}M01.XML"), '<xml/>')
    make_clip(File.join(base, 'SUB', "#{clip}S03.MP4"))
    touch(File.join(base, 'THMBNL', "#{clip}T01.JPG"), "\xFF\xD8")
    File.join(base, 'CLIP', "#{clip}.MP4")
  end

  describe '.collect' do
    it 'keeps only camera clips and counts what it left out' do
      clip = sony_card('Den1_A')
      touch(File.join(@root, '.Spotlight-V100', 'Store', 'x.MP4'))
      result = Nahrani.collect([@root])
      expect(result[:videos]).to eq([clip])
      expect(result[:skipped][:appledouble].size).to eq(1)
      expect(result[:skipped][:proxy].size).to eq(1)
      expect(result[:skipped][:thumbnail].size).to eq(1)
      expect(result[:skipped][:other].size).to eq(1) # XML sidecar
      expect(result[:skipped].values.flatten).not_to include(a_string_including('.Spotlight-V100'))
    end

    it 'leaves photos out unless asked, and flags unsupported containers and empty files' do
      touch(File.join(@root, 'foto.jpg'), "\xFF\xD8")
      touch(File.join(@root, 'export.mkv'))
      touch(File.join(@root, 'prazdny.MP4'), '')
      result = Nahrani.collect([@root])
      expect(result[:videos]).to be_empty
      expect(result[:skipped][:image].map { |p| File.basename(p) }).to eq(['foto.jpg'])
      expect(result[:skipped][:unsupported].map { |p| File.basename(p) }).to eq(['export.mkv'])
      expect(result[:skipped][:empty].map { |p| File.basename(p) }).to eq(['prazdny.MP4'])
      expect(Nahrani.collect([@root], images: true)[:images].map { |p| File.basename(p) }).to eq(['foto.jpg'])
    end

    it 'accepts single files as well as folders' do
      clip = make_clip(File.join(@root, 'volny', 'C0009.MP4'))
      expect(Nahrani.collect([clip])[:videos]).to eq([clip])
    end
  end

  describe '.probe' do
    it 'reads duration, picture and audio' do
      info = Nahrani.probe(make_clip(File.join(@root, 'a.MP4')))
      expect(info[:duration]).to be_within(0.1).of(1.0)
      expect(info.values_at(:width, :height, :fps)).to eq([160, 90, 25.0])
      expect(info[:audio]).to be(true)
    end

    it 'notices a clip without sound' do
      expect(Nahrani.probe(make_clip(File.join(@root, 'b.MP4'), audio: false))[:audio]).to be(false)
    end

    it 'returns nil for a file it cannot read' do
      expect(Nahrani.probe(touch(File.join(@root, 'rozbity.MP4'), 'not a video'))).to be_nil
    end
  end

  describe '.card_of' do
    it 'names the card folder above PRIVATE, else the parent folder' do
      expect(Nahrani.card_of('/Volumes/P7/Rozhovory/Den 1 B/PRIVATE/M4ROOT/CLIP/C0001.MP4')).to eq('Den_1_B')
      expect(Nahrani.card_of('/Volumes/P7/Den1_A/C0001.MP4')).to eq('Den1_A')
    end
  end

  describe '.plan' do
    let(:a) { '/Volumes/P7/Den1_A/PRIVATE/M4ROOT/CLIP/C0001.MP4' }
    let(:b) { '/Volumes/P7/Den1_B/PRIVATE/M4ROOT/CLIP/C0001.MP4' }
    let(:c) { '/Volumes/P7/Den1_A/PRIVATE/M4ROOT/CLIP/C0002.MP4' }

    it 'passes unique new clips straight through' do
      result = Nahrani.plan([a, c], existing_paths: [])
      expect(result[:add]).to eq([a, c])
      expect(result[:clashes]).to be_empty
    end

    it 'skips clips already in the library' do
      result = Nahrani.plan([a, c], existing_paths: [a])
      expect(result[:already]).to eq([a])
      expect(result[:add]).to eq([c])
    end

    it 'reports two cameras with the same clip name and adds nothing' do
      result = Nahrani.plan([a, b, c], existing_paths: [])
      expect(result[:clashes]).to eq('c0001' => [a, b])
      expect(result[:add]).to be_empty
    end

    it 'reports a new clip whose name is already taken in the library' do
      result = Nahrani.plan([b], existing_paths: [a])
      expect(result[:clashes]).to eq('c0001' => [b])
    end

    it 'with a link folder, renames clashing clips by card and adds them' do
      result = Nahrani.plan([a, b, c], existing_paths: [], link_dir: '/lib/odkazy')
      expect(result[:clashes]).to be_empty
      expect(result[:links]).to eq([['/lib/odkazy/Den1_A_C0001.MP4', a], ['/lib/odkazy/Den1_B_C0001.MP4', b]])
      expect(result[:add]).to eq(['/lib/odkazy/Den1_A_C0001.MP4', '/lib/odkazy/Den1_B_C0001.MP4', c])
    end
  end

  describe '.make_links!' do
    it 'creates symlinks, and is happy to find the same ones on a re-run' do
      target = touch(File.join(@root, 'Den1_B', 'C0001.MP4'))
      link = File.join(@root, 'odkazy', 'Den1_B_C0001.MP4')
      2.times { Nahrani.make_links!([[link, target]]) }
      expect(File.readlink(link)).to eq(target)
    end

    it 'refuses to repoint a link that leads somewhere else' do
      link = File.join(@root, 'odkazy', 'X_C0001.MP4')
      Nahrani.make_links!([[link, touch(File.join(@root, 'jiny.MP4'))]])
      expect { Nahrani.make_links!([[link, touch(File.join(@root, 'C0001.MP4'))]]) }
        .to raise_error(ArgumentError, /jinam/)
    end
  end

  describe '.estimate' do
    it 'uses the measured M2 speeds (seconds)' do
      est = Nahrani.estimate([60.0, 60.0], jobs: 2)
      expect(est[:prepis]).to be_within(0.01).of((24 + 15) * 2 / 2.0 * 1.15)
      expect(est[:archy]).to be_within(0.01).of(15.0)
      expect(est[:popisy]).to be_within(0.01).of(10.0)
      expect(est[:celkem]).to be_within(0.01).of(est[:prepis] + est[:archy] + est[:popisy])
    end
  end

  describe 'command line' do
    let(:script) { File.expand_path('scan_footage.rb', __dir__) }

    it 'writes the list of clips to add and exits 0' do
      clip = sony_card('Den1_A')
      list = File.join(@root, 'seznam.txt')
      out = IO.popen([RbConfig.ruby, script, @root, '--list', list], err: [:child, :out], &:read)
      expect($?.exitstatus).to eq(0), out
      expect(File.read(list).lines.map(&:chomp)).to eq([clip])
      expect(out).to include('Klipy k nahrání: 1')
    end

    it 'exits 2 and writes no list when clip names clash' do
      sony_card('Den1_A')
      sony_card('Den1_B')
      list = File.join(@root, 'seznam.txt')
      out = IO.popen([RbConfig.ruby, script, @root, '--list', list], err: [:child, :out], &:read)
      expect($?.exitstatus).to eq(2)
      expect(out).to include('STEJNÁ JMÉNA')
      expect(File.exist?(list)).to be(false)
    end
  end
end
