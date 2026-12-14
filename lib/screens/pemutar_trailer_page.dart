import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

// Halaman pemutar trailer: bar durasi/suara/fullscreen di bawah saat portrait,
// tersembunyi saat landscape fullscreen dan muncul kembali ketika video diketuk
class PemutarTrailerPage extends StatefulWidget {
  final String judul;
  final String trailerKey;

  const PemutarTrailerPage({
    super.key,
    required this.judul,
    required this.trailerKey,
  });

  @override
  State<PemutarTrailerPage> createState() => _PemutarTrailerPageState();
}

class _PemutarTrailerPageState extends State<PemutarTrailerPage> {
  YoutubePlayerController? _controller;
  StreamSubscription<YoutubePlayerValue>? _langgananStatus;
  StreamSubscription<YoutubeVideoState>? _langgananProgres;
  Timer? _timerSembunyikanBar;

  // ValueNotifier agar tampilan di dalam OverlayPortal fullscreen selalu ikut ter-update
  final ValueNotifier<bool> _tampilkanBarFullscreen = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _dibisukanNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _sedangDiputarNotifier = ValueNotifier<bool>(false);

  bool _sudahSelesai = false;
  bool _sudahUnmuteAwal = false;
  bool _sedangGeserSlider = false;
  double _nilaiSliderGeser = 0;
  int _kunciPemutar = 0;
  Duration _posisi = Duration.zero;
  Duration _durasi = Duration.zero;
  String? _pesanError;

  @override
  void initState() {
    super.initState();
    _siapkanPemutar();
  }

  @override
  void dispose() {
    _timerSembunyikanBar?.cancel();
    _langgananStatus?.cancel();
    _langgananProgres?.cancel();
    _controller?.close();
    _tampilkanBarFullscreen.dispose();
    _dibisukanNotifier.dispose();
    _sedangDiputarNotifier.dispose();
    // Kembalikan orientasi bebas dan system bar normal saat meninggalkan halaman
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // Mematikan modul subtitle/CC bawaan YouTube lewat JavaScript API iframe
  void _matikanSubtitleBawaan(YoutubePlayerController controller) {
    try {
      controller.webViewController.runJavaScript('''
        (function() {
          if (typeof player !== 'undefined' && player) {
            if (typeof player.unloadModule === 'function') {
              player.unloadModule('captions');
              player.unloadModule('cc');
            }
            if (typeof player.setOption === 'function') {
              player.setOption('captions', 'track', {});
            }
          }
          var styleId = 'hide-yt-captions-style';
          if (!document.getElementById(styleId)) {
            var style = document.createElement('style');
            style.id = styleId;
            style.innerHTML = '.ytp-caption-window-container, .caption-window { display: none !important; opacity: 0 !important; }';
            document.head.appendChild(style);
          }
        })();
      ''');
    } catch (_) {
      // Abaikan jika WebView belum siap atau tidak mendukung runJavaScript
    }
  }

  // Memuat ulang pemutar trailer saat pengguna menarik ke bawah (pull-to-refresh) atau menekan Coba Lagi
  Future<void> _muatUlangTrailer() async {
    _timerSembunyikanBar?.cancel();
    await _langgananStatus?.cancel();
    await _langgananProgres?.cancel();
    await _controller?.close();

    if (!mounted) return;
    setState(() {
      _controller = null;
      _pesanError = null;
      _sudahUnmuteAwal = false;
      _sedangGeserSlider = false;
      _nilaiSliderGeser = 0;
      _posisi = Duration.zero;
      _durasi = Duration.zero;
      _kunciPemutar++;
    });

    _siapkanPemutar();
    if (mounted) {
      setState(() {});
    }
  }

  // Menyiapkan pemutar YouTube tanpa bar durasi ganda dan tanpa subtitle bawaan
  void _siapkanPemutar() {
    try {
      final controller = YoutubePlayerController(
        params: const YoutubePlayerParams(
          showControls: false,
          showFullscreenButton: false,
          showVideoAnnotations: false,
          enableCaption: false,
          captionLanguage: '',
          strictRelatedVideos: true,
          mute: false,
        ),
        onWebResourceError: (error) {
          // Hanya tampilkan error jika frame utama gagal dimuat;
          // abaikan pembatalan sub-resource/potongan video saat mempercepat (seek)
          if (error.isForMainFrame != true) return;
          if (!mounted) return;
          setState(() {
            _pesanError =
                'Trailer gagal dimuat. Periksa koneksi internet Anda lalu tarik ke bawah untuk muat ulang.';
          });
        },
      );

      // Putar layar ke landscape saat masuk fullscreen dan sembunyikan bar terlebih dulu
      controller.setFullScreenListener((isFullscreen) {
        _timerSembunyikanBar?.cancel();
        if (isFullscreen) {
          _tampilkanBarFullscreen.value = false;
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        } else {
          _tampilkanBarFullscreen.value = false;
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
          ]);
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        }
      });

      controller.loadVideoById(videoId: widget.trailerKey);

      // Pantau status pemutaran, durasi, unmute otomatis awal, dan selesai
      _langgananStatus = controller.stream.listen((value) {
        if (!mounted) return;

        if (value.hasError) {
          setState(() {
            _pesanError =
                'Trailer tidak dapat diputar (mungkin dibatasi oleh pemilik video atau sedang offline).';
          });
          return;
        }

        // Pastikan suara aktif dan subtitle bawaan YouTube mati saat video mulai diputar
        if (value.playerState == PlayerState.playing) {
          _matikanSubtitleBawaan(controller);
          if (!_sudahUnmuteAwal) {
            _sudahUnmuteAwal = true;
            controller.unMute();
            controller.setVolume(100);
          }
        }

        _sedangDiputarNotifier.value = value.playerState == PlayerState.playing;

        final bool selesaiBaru =
            _sudahSelesai || value.playerState == PlayerState.ended;

        setState(() {
          if (value.metaData.duration > Duration.zero) {
            _durasi = value.metaData.duration;
          }
          _sudahSelesai = selesaiBaru;
        });
      });

      // Pantau posisi waktu video untuk slider durasi di bawah
      _langgananProgres = controller.videoStateStream.listen((state) {
        if (!mounted || _sedangGeserSlider) return;
        setState(() {
          _posisi = state.position;
        });
      });

      _controller = controller;
    } catch (_) {
      // Fallback aman jika platform tidak mendukung WebView
      _pesanError =
          'Pemutar trailer in-app belum didukung di platform ini. Jalankan di Android/iOS/Web.';
    }
  }

  // Memunculkan atau menyembunyikan bar bawah saat layar fullscreen diketuk
  void _toggleBarFullscreen() {
    final bool tampilBaru = !_tampilkanBarFullscreen.value;
    _tampilkanBarFullscreen.value = tampilBaru;

    if (tampilBaru) {
      _jadwalkanSembunyikanBar();
    } else {
      _timerSembunyikanBar?.cancel();
    }
  }

  // Menyembunyikan bar fullscreen otomatis setelah 3.5 detik jika tidak disentuh
  void _jadwalkanSembunyikanBar() {
    _timerSembunyikanBar?.cancel();
    _timerSembunyikanBar = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted) return;
      _tampilkanBarFullscreen.value = false;
    });
  }

  // Memutar atau menjeda video dari tombol kontrol
  Future<void> _togglePutar() async {
    final controller = _controller;
    if (controller == null) return;

    if (_sedangDiputarNotifier.value) {
      await controller.pauseVideo();
    } else {
      if (_durasi > Duration.zero && _posisi >= _durasi) {
        await controller.seekTo(seconds: 0, allowSeekAhead: true);
      }
      await controller.playVideo();
    }

    if (_tampilkanBarFullscreen.value) {
      _jadwalkanSembunyikanBar();
    }
  }

  // Mengaktifkan atau membisukan suara
  Future<void> _toggleSuara() async {
    final controller = _controller;
    if (controller == null) return;

    if (_dibisukanNotifier.value) {
      await controller.unMute();
      await controller.setVolume(100);
    } else {
      await controller.mute();
    }

    _dibisukanNotifier.value = !_dibisukanNotifier.value;
    if (_tampilkanBarFullscreen.value) {
      _jadwalkanSembunyikanBar();
    }
  }

  // Format durasi menjadi mm:ss
  String _formatDurasi(Duration durasi) {
    final int menit = durasi.inMinutes;
    final int detik = durasi.inSeconds.remainder(60);
    return '${menit.toString().padLeft(2, '0')}:${detik.toString().padLeft(2, '0')}';
  }

  // Bar bawah: slider durasi, waktu mm:ss, tombol suara, dan tombol fullscreen
  Widget _buildBarBawah(
    YoutubePlayerController controller, {
    required bool isFullscreen,
    required Duration posisiAktif,
  }) {
    final double maksDetik = _durasi.inSeconds > 0
        ? _durasi.inSeconds.toDouble()
        : 1;
    final double posisiDetik = (_sedangGeserSlider
            ? _nilaiSliderGeser
            : posisiAktif.inSeconds.toDouble())
        .clamp(0.0, maksDetik);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Slider(
          value: posisiDetik,
          max: maksDetik,
          onChangeStart: (nilai) {
            setState(() {
              _sedangGeserSlider = true;
              _nilaiSliderGeser = nilai;
            });
            if (isFullscreen) {
              _jadwalkanSembunyikanBar();
            }
          },
          onChanged: (nilai) {
            // Update posisi visual saja saat digeser agar tidak membanjiri seekTo ke YouTube
            setState(() {
              _nilaiSliderGeser = nilai;
              _posisi = Duration(seconds: nilai.toInt());
            });
            if (isFullscreen) {
              _jadwalkanSembunyikanBar();
            }
          },
          onChangeEnd: (nilai) {
            // Panggil seekTo sekali saja saat jari dilepas agar pemutaran tidak error
            setState(() {
              _sedangGeserSlider = false;
              _posisi = Duration(seconds: nilai.toInt());
            });
            controller.seekTo(seconds: nilai, allowSeekAhead: true);
            if (isFullscreen) {
              _jadwalkanSembunyikanBar();
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (isFullscreen)
                ValueListenableBuilder<bool>(
                  valueListenable: _sedangDiputarNotifier,
                  builder: (context, sedangDiputar, _) {
                    return IconButton(
                      onPressed: _togglePutar,
                      icon: Icon(sedangDiputar ? Icons.pause : Icons.play_arrow),
                      tooltip: sedangDiputar ? 'Jeda' : 'Putar',
                    );
                  },
                ),
              Text(
                '${_formatDurasi(posisiAktif)} / ${_formatDurasi(_durasi)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Spacer(),
              ValueListenableBuilder<bool>(
                valueListenable: _dibisukanNotifier,
                builder: (context, dibisukan, _) {
                  return IconButton(
                    onPressed: _toggleSuara,
                    icon: Icon(dibisukan ? Icons.volume_off : Icons.volume_up),
                    tooltip: dibisukan ? 'Aktifkan suara' : 'Bisukan',
                  );
                },
              ),
              IconButton(
                onPressed: () => controller.toggleFullScreen(),
                icon: Icon(
                  isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                tooltip: isFullscreen ? 'Keluar Fullscreen' : 'Fullscreen',
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Lapisan interaksi fullscreen: tersembunyi dulu, ketuk di mana saja untuk memunculkan bar
  Widget _buildOverlayFullscreen(YoutubePlayerController controller) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Ketuk area video di mana saja untuk memunculkan/menyembunyikan bar bawah
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleBarFullscreen,
          ),
        ),

        // Bar bawah hanya muncul saat pengguna mengetuk layar fullscreen
        ValueListenableBuilder<bool>(
          valueListenable: _tampilkanBarFullscreen,
          builder: (context, tampil, _) {
            if (!tampil) return const SizedBox.shrink();

            return Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: StreamBuilder<YoutubeVideoState>(
                  stream: controller.videoStateStream,
                  initialData: YoutubeVideoState(position: _posisi),
                  builder: (context, snapshot) {
                    final Duration posisiLive =
                        snapshot.data?.position ?? _posisi;
                    return _buildBarBawah(
                      controller,
                      isFullscreen: true,
                      posisiAktif: posisiLive,
                    );
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    // Kirim status _sudahSelesai secara diam-diam saat kembali ke halaman detail
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (controller != null && controller.value.fullScreenOption.enabled) {
          controller.exitFullScreen();
          return;
        }
        Navigator.pop(context, _sudahSelesai);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.judul),
        ),
        body: RefreshIndicator(
          onRefresh: _muatUlangTrailer,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: constraints.maxHeight,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Pemutar video tanpa bar durasi bawaan YouTube
                        Expanded(
                          child: Center(
                            child: _pesanError != null || controller == null
                                ? Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.wifi_off_outlined,
                                            size: 40,
                                            color: Colors.white54,
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            _pesanError ??
                                                'Trailer tidak dapat dimuat.',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          ElevatedButton.icon(
                                            onPressed: _muatUlangTrailer,
                                            icon: const Icon(Icons.refresh),
                                            label: const Text('Coba Lagi'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: YoutubePlayer(
                                      key: ValueKey('yt-$_kunciPemutar'),
                                      controller: controller,
                                      aspectRatio: 16 / 9,
                                      autoFullScreen: false,
                                      enableFullScreenOnVerticalDrag: false,
                                      controlsBuilder: (context, isFullscreen) {
                                        if (!isFullscreen) {
                                          return const SizedBox.shrink();
                                        }
                                        return _buildOverlayFullscreen(
                                          controller,
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ),

                        // Bar durasi, suara, dan tombol fullscreen tetap berada di bawah pada mode portrait
                        if (_pesanError == null && controller != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: _buildBarBawah(
                              controller,
                              isFullscreen: false,
                              posisiAktif: _posisi,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
