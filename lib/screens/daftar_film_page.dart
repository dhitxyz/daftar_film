import 'dart:async';
import 'package:flutter/material.dart';
import '../models/film.dart';
import '../services/film_storage.dart';
import '../widgets/rating_bintang.dart';
import '../widgets/slide_back_route.dart';
import 'detail_film_page.dart';
import 'form_film_page.dart';

// Halaman utama untuk menampilkan daftar film berdasarkan status tonton
class DaftarFilmPage extends StatefulWidget {
  const DaftarFilmPage({super.key});

  @override
  State<DaftarFilmPage> createState() => _DaftarFilmPageState();
}

class _DaftarFilmPageState extends State<DaftarFilmPage> {
  final FilmStorage _storage = FilmStorage();
  final TextEditingController _cariController = TextEditingController();
  final FocusNode _cariFocusNode = FocusNode();
  List<Film> _daftarFilm = [];
  bool _sedangMemuat = true;
  bool _modeCari = false;
  String _kataKunci = '';
  // Mengunci geser TabBarView sementara hanya saat jari sedang menyentuh kartu film
  int _jumlahSentuhanKartu = 0;
  // Menonaktifkan swipe kartu sementara saat daftar sedang di-scroll vertikal
  bool _sedangScrollDaftar = false;
  // Menyimpan id kartu yang sedang terbuka tombol aksinya agar hanya satu kartu terbuka sekaligus
  String? _idKartuTerbuka;
  Timer? _timerSelesaiScroll;

  bool get _kunciGeserTab => _jumlahSentuhanKartu > 0;

  // Membuka mode pencarian lokal di AppBar
  void _bukaModeCari() {
    setState(() {
      _modeCari = true;
      _idKartuTerbuka = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _cariFocusNode.requestFocus();
      }
    });
  }

  // Menutup mode pencarian dan mengembalikan judul Daftar Film Ditonton
  void _tutupModeCari() {
    _cariController.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _modeCari = false;
      _kataKunci = '';
    });
  }

  // Mengunci swipe kartu selama scroll vertikal berlangsung + jeda singkat agar scroll tetap mulus
  bool _tanganiNotifikasiScroll(ScrollNotification notifikasi) {
    if (notifikasi.metrics.axis != Axis.vertical) return false;

    if (notifikasi is ScrollStartNotification ||
        notifikasi is ScrollUpdateNotification) {
      _timerSelesaiScroll?.cancel();
      if (!_sedangScrollDaftar || _idKartuTerbuka != null) {
        setState(() {
          _sedangScrollDaftar = true;
          _idKartuTerbuka = null;
        });
      }
    } else if (notifikasi is ScrollEndNotification) {
      _timerSelesaiScroll?.cancel();
      _timerSelesaiScroll = Timer(const Duration(milliseconds: 220), () {
        if (!mounted) return;
        setState(() {
          _sedangScrollDaftar = false;
        });
      });
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _muatDataFilm();
  }

  @override
  void dispose() {
    _timerSelesaiScroll?.cancel();
    _cariController.dispose();
    _cariFocusNode.dispose();
    super.dispose();
  }

  // Memuat daftar film dari SharedPreferences saat halaman pertama dibuka
  Future<void> _muatDataFilm() async {
    final List<Film> data = await _storage.loadFilms();

    if (!mounted) return;
    setState(() {
      _daftarFilm = data;
      _sedangMemuat = false;
    });
  }

  // Menyimpan pembaruan daftar film yang berasal dari Jelajah TMDB di dalam halaman tambah
  Future<void> _simpanDaftarDariJelajah(List<Film> daftarTerbaru) async {
    await _storage.saveFilms(daftarTerbaru);
    if (!mounted) return;
    setState(() {
      _daftarFilm = daftarTerbaru;
    });
  }

  // Membuka halaman form tambah film (berisi input manual sekaligus tombol Jelajah TMDB)
  Future<void> _bukaFormTambah() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final Film? filmBaru = await Navigator.push<Film>(
      context,
      SlideBackPageRoute(
        builder: (context) => FormFilmPage(
          daftarFilmAwal: _daftarFilm,
          onDaftarDiperbarui: _simpanDaftarDariJelajah,
        ),
      ),
    );

    if (filmBaru == null) return;

    final List<Film> daftarBaru = [..._daftarFilm, filmBaru];
    await _storage.saveFilms(daftarBaru);

    if (!mounted) return;
    setState(() {
      _daftarFilm = daftarBaru;
    });
  }

  // Membuka halaman detail lalu menyimpan seluruh perubahan daftar (tambah, ubah, atau hapus)
  Future<void> _bukaDetailFilm(Film film) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_jumlahSentuhanKartu != 0) {
      setState(() {
        _jumlahSentuhanKartu = 0;
      });
    }

    await Navigator.push<void>(
      context,
      SlideBackPageRoute(
        builder: (context) => DetailFilmPage(
          film: film,
          daftarFilmAwal: _daftarFilm,
          heroTag: film.posterUrl.isNotEmpty ? 'poster-daftar-${film.id}' : null,
          onDaftarDiperbarui: _simpanDaftarDariJelajah,
        ),
      ),
    );
  }

  // Menampilkan AlertDialog konfirmasi sebelum menghapus film lewat gestur geser kiri
  Future<bool> _tampilkanDialogKonfirmasiHapus(Film film) async {
    final bool? setuju = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Film'),
          content: Text('Yakin ingin menghapus "${film.judul}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
              ),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    return setuju == true;
  }

  // Menghapus film dari daftar setelah konfirmasi dialog dan menyimpannya ke FilmStorage
  Future<void> _konfirmasiDanHapusFilm(Film film) async {
    final bool setuju = await _tampilkanDialogKonfirmasiHapus(film);
    if (!setuju || !mounted) return;
    await _hapusFilmDariDaftar(film);
  }

  // Menghapus film dari daftar dan menyimpannya ke FilmStorage
  Future<void> _hapusFilmDariDaftar(Film film) async {
    final List<Film> daftarBaru =
        _daftarFilm.where((item) => item.id != film.id).toList();
    setState(() {
      _daftarFilm = daftarBaru;
      _jumlahSentuhanKartu = 0;
      _idKartuTerbuka = null;
    });
    await _storage.saveFilms(daftarBaru);
  }

  // Memindahkan status film lewat gestur geser kanan (disertai opsi Urungkan)
  Future<void> _pindahStatusViaSwipe(Film film) async {
    final String statusLama = film.status;
    final String statusBaru = statusLama == Film.statusInginDitonton
        ? Film.statusSudahDitonton
        : Film.statusInginDitonton;
    final Film filmDiperbarui = film.copyWith(status: statusBaru);

    final List<Film> daftarBaru = _daftarFilm
        .map((item) => item.id == film.id ? filmDiperbarui : item)
        .toList();

    setState(() {
      _daftarFilm = daftarBaru;
      _jumlahSentuhanKartu = 0;
      _idKartuTerbuka = null;
    });
    await _storage.saveFilms(daftarBaru);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final snackController = messenger.showSnackBar(
      SnackBar(
        content: Text('"${film.judul}" dipindahkan ke $statusBaru.'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () async {
            final List<Film> daftarKembalikan = _daftarFilm
                .map(
                  (item) => item.id == film.id
                      ? item.copyWith(status: statusLama)
                      : item,
                )
                .toList();
            setState(() {
              _daftarFilm = daftarKembalikan;
            });
            await _storage.saveFilms(daftarKembalikan);
          },
        ),
      ),
    );

    // Pastikan SnackBar selalu hilang otomatis setelah 2 detik meski ada tombol Urungkan
    Future.delayed(const Duration(seconds: 2), snackController.close);
  }

  // Menyaring daftar film sesuai tab status (terbaru ditambahkan di paling atas) dan kata kunci pencarian lokal
  List<Film> _filmBerdasarkanStatus(String status, {bool pakaiPencarian = true}) {
    final String query = pakaiPencarian ? _kataKunci.trim().toLowerCase() : '';
    return _daftarFilm.reversed.where((film) {
      if (film.status != status) return false;
      if (query.isEmpty) return true;
      return film.judul.toLowerCase().contains(query) ||
          film.genre.toLowerCase().contains(query) ||
          film.tahunRilis.toString().contains(query);
    }).toList();
  }

  // Membangun tampilan kartu film bergaya Dark Cinema
  Widget _buildKartuFilm(Film film) {
    final ColorScheme skema = Theme.of(context).colorScheme;
    final bool sudahDitonton = film.status == Film.statusSudahDitonton;

    // Fallback ikon poster jika tidak ada URL poster atau sedang offline
    final Widget posterFallback = Container(
      width: 52,
      height: 68,
      decoration: BoxDecoration(
        color: sudahDitonton
            ? const Color(0xFF1F2B24)
            : skema.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: sudahDitonton
              ? const Color(0xFF2E5940)
              : skema.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Icon(
        sudahDitonton ? Icons.check_circle_outline : Icons.movie_outlined,
        color: sudahDitonton ? const Color(0xFF4ADE80) : skema.primary,
        size: 26,
      ),
    );

    // Tampilkan poster resmi TMDB dengan transisi Hero, dan fallback aman saat offline
    final Widget tampilanPoster = film.posterUrl.isNotEmpty
        ? Hero(
            tag: 'poster-daftar-${film.id}',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                film.posterUrl,
                width: 52,
                height: 68,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => posterFallback,
              ),
            ),
          )
        : posterFallback;

    // Listener mengunci geser TabBarView saat jari menyentuh kartu, sehingga swipe kartu & swipe tab sama-sama mulus
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Listener(
        onPointerDown: (_) {
          setState(() {
            _jumlahSentuhanKartu++;
          });
        },
        onPointerUp: (_) {
          if (_jumlahSentuhanKartu > 0) {
            setState(() {
              _jumlahSentuhanKartu--;
            });
          }
        },
        onPointerCancel: (_) {
          if (_jumlahSentuhanKartu > 0) {
            setState(() {
              _jumlahSentuhanKartu--;
            });
          }
        },
        child: _KartuGeserAksi(
          key: ValueKey('${film.id}-${film.status}'),
          terbuka: _idKartuTerbuka == film.id,
          nonaktif: _sedangScrollDaftar,
          sudahDitonton: sudahDitonton,
          onUbahTerbuka: (buka) {
            setState(() {
              _idKartuTerbuka = buka ? film.id : null;
            });
          },
          onPindahStatus: () => _pindahStatusViaSwipe(film),
          onHapus: () => _konfirmasiDanHapusFilm(film),
          child: Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                if (_idKartuTerbuka != null) {
                  setState(() {
                    _idKartuTerbuka = null;
                  });
                  return;
                }
                _bukaDetailFilm(film);
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    tampilanPoster,
                    const SizedBox(width: 14),

                    // Informasi judul, badge genre/tahun, dan rating bintang
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            film.judul,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _buildBadgeKecil(film.genre),
                              _buildBadgeKecil(film.tahunRilis.toString()),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              RatingBintang(
                                rating: film.rating,
                                readOnly: true,
                                ukuran: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                film.rating == 0
                                    ? 'Belum dinilai'
                                    : '${film.rating}/5',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Icon(
                      Icons.chevron_right,
                      color: Colors.white38,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Badge kecil untuk menampilkan genre dan tahun rilis
  Widget _buildBadgeKecil(String teks) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF23232E),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.white70,
        ),
      ),
    );
  }

  // Membangun tampilan daftar film untuk satu tab memakai ListView.builder
  Widget _buildDaftarTab(String status) {
    if (_sedangMemuat) {
      return const Center(child: CircularProgressIndicator());
    }

    final List<Film> semuaTab =
        _filmBerdasarkanStatus(status, pakaiPencarian: false);
    final List<Film> daftarTab = _filmBerdasarkanStatus(status);

    // Jika tab memang belum punya film, tampilkan empty state "Belum ada data"
    if (semuaTab.isEmpty) {
      final bool tabSudah = status == Film.statusSudahDitonton;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tabSudah
                    ? Icons.movie_filter_outlined
                    : Icons.movie_creation_outlined,
                size: 48,
                color: Colors.white24,
              ),
              const SizedBox(height: 12),
              const Text(
                'Belum ada data',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tabSudah
                    ? 'Geser kiri kartu film lalu ketuk tombol status untuk memindahkan ke sini'
                    : 'Tekan tombol + untuk menambah film pertama Anda',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    // Jika ada film tetapi tidak cocok dengan kata kunci pencarian
    if (daftarTab.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off, size: 42, color: Colors.white24),
              const SizedBox(height: 10),
              Text(
                'Tidak ada film yang cocok dengan "$_kataKunci"',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () {
                  _cariController.clear();
                  setState(() {
                    _kataKunci = '';
                  });
                },
                child: const Text('Hapus pencarian'),
              ),
            ],
          ),
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: _tanganiNotifikasiScroll,
      child: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
        itemCount: daftarTab.length,
        itemBuilder: (context, index) => _buildKartuFilm(daftarTab[index]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme skema = Theme.of(context).colorScheme;
    final int jumlahIngin =
        _filmBerdasarkanStatus(Film.statusInginDitonton).length;
    final int jumlahSudah =
        _filmBerdasarkanStatus(Film.statusSudahDitonton).length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: _modeCari
              ? IconButton(
                  onPressed: _tutupModeCari,
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Tutup pencarian',
                )
              : null,
          title: _modeCari
              ? TextField(
                  controller: _cariController,
                  focusNode: _cariFocusNode,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                  onChanged: (value) {
                    setState(() {
                      _kataKunci = value;
                    });
                  },
                  onSubmitted: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  decoration: const InputDecoration(
                    hintText: 'Cari judul, genre, atau tahun...',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: Colors.white38,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                )
              : const Text('Daftar Film Ditonton'),
          actions: [
            if (_modeCari)
              IconButton(
                onPressed: _kataKunci.isNotEmpty
                    ? () {
                        _cariController.clear();
                        setState(() {
                          _kataKunci = '';
                        });
                      }
                    : _tutupModeCari,
                icon: const Icon(Icons.close),
                tooltip: _kataKunci.isNotEmpty
                    ? 'Hapus pencarian'
                    : 'Tutup pencarian',
              )
            else
              IconButton(
                onPressed: _bukaModeCari,
                icon: const Icon(Icons.search),
                tooltip: 'Cari film',
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(54),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: skema.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: skema.outline),
              ),
              // TabBar bergaya pill lengkap dengan jumlah film di tiap tab
              child: TabBar(
                onTap: (_) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  if (_idKartuTerbuka != null) {
                    setState(() {
                      _idKartuTerbuka = null;
                    });
                  }
                },
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: skema.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                tabs: [
                  Tab(
                    height: 36,
                    text: '${Film.statusInginDitonton} ($jumlahIngin)',
                  ),
                  Tab(
                    height: 36,
                    text: '${Film.statusSudahDitonton} ($jumlahSudah)',
                  ),
                ],
              ),
            ),
          ),
        ),
        // Geser TabBarView aktif di area kosong, namun dikunci sementara saat jari menggeser kartu film
        body: TabBarView(
          physics: _kunciGeserTab
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(),
          children: [
            _buildDaftarTab(Film.statusInginDitonton),
            _buildDaftarTab(Film.statusSudahDitonton),
          ],
        ),
        // Tombol '+' langsung membuka halaman Tambah Film
        floatingActionButton: FloatingActionButton(
          onPressed: _bukaFormTambah,
          tooltip: 'Tambah Film',
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}

// Widget geser kiri untuk menampilkan 2 tombol aksi di kanan kartu (Pindah Status & Hapus)
class _KartuGeserAksi extends StatefulWidget {
  final Widget child;
  final bool terbuka;
  final bool nonaktif;
  final bool sudahDitonton;
  final ValueChanged<bool> onUbahTerbuka;
  final VoidCallback onPindahStatus;
  final VoidCallback onHapus;

  const _KartuGeserAksi({
    super.key,
    required this.child,
    required this.terbuka,
    required this.nonaktif,
    required this.sudahDitonton,
    required this.onUbahTerbuka,
    required this.onPindahStatus,
    required this.onHapus,
  });

  @override
  State<_KartuGeserAksi> createState() => _KartuGeserAksiState();
}

class _KartuGeserAksiState extends State<_KartuGeserAksi>
    with SingleTickerProviderStateMixin {
  static const double _lebarTombol = 72;
  static const double _lebarTotalAksi = _lebarTombol * 2;

  late final AnimationController _animController;
  Animation<double>? _animasiGeser;
  double _geserX = 0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
        if (_animasiGeser != null) {
          setState(() {
            _geserX = _animasiGeser!.value;
          });
        }
      });
    _geserX = widget.terbuka ? -_lebarTotalAksi : 0;
  }

  @override
  void didUpdateWidget(covariant _KartuGeserAksi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.terbuka && _geserX != 0) {
      _animasikanKe(0);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _animasikanKe(double target) {
    _animController.stop();
    _animasiGeser = Tween<double>(begin: _geserX, end: target).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController
      ..reset()
      ..forward();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (widget.nonaktif) return;
    _animController.stop();
    setState(() {
      _geserX = (_geserX + details.delta.dx).clamp(-_lebarTotalAksi, 0.0);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (widget.nonaktif) return;
    final double kecepatanX = details.primaryVelocity ?? 0;
    final bool harusBuka =
        kecepatanX < -250 || (kecepatanX <= 250 && _geserX < -_lebarTotalAksi * 0.35);

    _animasikanKe(harusBuka ? -_lebarTotalAksi : 0);
    widget.onUbahTerbuka(harusBuka);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // 2 tombol aksi di sisi kanan yang muncul saat kartu digeser ke kiri
            Positioned.fill(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Tombol pindah status (Sudah Ditonton / Ingin Ditonton)
                  SizedBox(
                    width: _lebarTombol,
                    height: double.infinity,
                    child: Material(
                      color: widget.sudahDitonton
                          ? const Color(0xFF4B5563)
                          : const Color(0xFF1F7A4C),
                      child: InkWell(
                        onTap: widget.onPindahStatus,
                        child: Tooltip(
                          message: widget.sudahDitonton
                              ? 'Pindah ke ${Film.statusInginDitonton}'
                              : 'Tandai ${Film.statusSudahDitonton}',
                          child: Center(
                            child: Icon(
                              widget.sudahDitonton
                                  ? Icons.bookmark_border
                                  : Icons.check_circle_outline,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Tombol hapus film (merah dengan ikon tempat sampah)
                  SizedBox(
                    width: _lebarTombol,
                    height: double.infinity,
                    child: Material(
                      color: const Color(0xFFFF1F3D),
                      child: InkWell(
                        onTap: widget.onHapus,
                        child: const Tooltip(
                          message: 'Hapus Film',
                          child: Center(
                            child: Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Kartu utama yang bisa digeser ke kiri/kanan
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              child: Transform.translate(
                offset: Offset(_geserX, 0),
                child: widget.child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
