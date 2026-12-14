import 'dart:async';
import 'package:flutter/material.dart';
import '../models/film.dart';
import '../services/tmdb_service.dart';
import '../widgets/slide_back_route.dart';
import 'detail_film_page.dart';
import 'pemutar_trailer_page.dart';

// Halaman Untuk Kamu (Jelajah Film TMDB) bergaya streaming dengan hero banner, kategori unik, & cuplikan vertikal
class JelajahTmdbPage extends StatefulWidget {
  final List<Film> daftarFilmAwal;

  const JelajahTmdbPage({
    super.key,
    required this.daftarFilmAwal,
  });

  @override
  State<JelajahTmdbPage> createState() => _JelajahTmdbPageState();
}

class _JelajahTmdbPageState extends State<JelajahTmdbPage> {
  static const int _batasCuplikanVertikal = 5;
  // Awal halaman besar agar hero carousel langsung menampilkan poster di kiri & kanan (infinite loop)
  static const int _halamanAwalHero = 1000;

  final TmdbService _tmdbService = TmdbService();
  final TextEditingController _cariController = TextEditingController();
  final FocusNode _cariFocusNode = FocusNode();
  final PageController _heroController = PageController(
    viewportFraction: 0.84,
    initialPage: _halamanAwalHero,
  );

  late List<Film> _daftarFilm;
  bool _adaPerubahan = false;

  // State untuk mode tampilan Untuk Kamu (sudah didepublikasi agar tidak redundan antar baris)
  bool _sedangMemuatKatalog = true;
  String? _pesanErrorKatalog;
  List<HasilCariTmdb> _daftarHero = [];
  List<HasilCariTmdb> _daftarRekomendasi = [];
  List<HasilCariTmdb> _daftarTren = [];
  List<HasilCariTmdb> _daftarSedangTayang = [];
  List<HasilCariTmdb> _daftarTopRated = [];
  List<HasilCariTmdb> _daftarCuplikanVertikal = [];
  int _indeksHero = 0;

  // State untuk mode pencarian langsung di AppBar
  bool _modeCari = false;
  String _kataKunciAktif = '';
  String _teksPencarian = '';
  Timer? _debounceCari;
  int _urutanCari = 0;
  int _halamanCari = 1;
  bool _masihAdaHalamanCari = false;
  bool _sedangMencari = false;
  bool _sedangMuatBerikutnya = false;
  List<HasilCariTmdb> _hasilCari = [];
  String? _pesanErrorCari;

  final Set<int> _sedangMenambahId = {};
  int? _sedangMemuatTrailerId;

  @override
  void initState() {
    super.initState();
    _daftarFilm = [...widget.daftarFilmAwal];
    _muatKatalogUntukKamu();
  }

  @override
  void dispose() {
    _debounceCari?.cancel();
    _cariController.dispose();
    _cariFocusNode.dispose();
    _heroController.dispose();
    super.dispose();
  }

  // Mencari film tersimpan yang cocok berdasarkan tmdbId atau judul
  Film? _cariFilmTersimpan(HasilCariTmdb item) {
    final String judulKecil = item.judul.toLowerCase();
    for (final film in _daftarFilm) {
      if ((item.tmdbId > 0 && film.tmdbId == item.tmdbId) ||
          film.judul.toLowerCase() == judulKecil) {
        return film;
      }
    }
    return null;
  }

  // Mengambil film unik yang belum tampil di section sebelumnya agar katalog tidak terasa berulang
  List<HasilCariTmdb> _ambilUnik(
    List<HasilCariTmdb> sumber,
    Set<int> sudahDipakai, {
    int? batas,
  }) {
    final List<HasilCariTmdb> hasil = [];
    for (final item in sumber) {
      if (sudahDipakai.contains(item.tmdbId)) continue;
      sudahDipakai.add(item.tmdbId);
      hasil.add(item);
      if (batas != null && hasil.length >= batas) break;
    }
    return hasil;
  }

  // Memuat semua kategori secara paralel lalu menghapus duplikat antar section
  Future<void> _muatKatalogUntukKamu() async {
    setState(() {
      _sedangMemuatKatalog = true;
      _pesanErrorKatalog = null;
    });

    final List<ResponCariTmdb> hasil = await Future.wait([
      _tmdbService.ambilFilmTrending(page: 1),
      _tmdbService.ambilFilmPopuler(page: 1),
      _tmdbService.ambilFilmSedangTayang(page: 1),
      _tmdbService.ambilFilmTopRated(page: 1),
      _tmdbService.ambilFilmPopuler(page: 2),
    ]);

    if (!mounted) return;

    final ResponCariTmdb responTrending = hasil[0];
    final ResponCariTmdb responPopuler1 = hasil[1];
    final ResponCariTmdb responSedangTayang = hasil[2];
    final ResponCariTmdb responTopRated = hasil[3];
    final ResponCariTmdb responPopuler2 = hasil[4];

    final bool semuaKosong = responTrending.hasil.isEmpty &&
        responPopuler1.hasil.isEmpty &&
        responSedangTayang.hasil.isEmpty &&
        responTopRated.hasil.isEmpty;

    final Set<int> sudahDipakai = {};

    // 1. Hero banner: 5 film teratas yang sedang tren
    final List<HasilCariTmdb> hero = _ambilUnik(
      responTrending.hasil.isNotEmpty
          ? responTrending.hasil
          : responPopuler1.hasil,
      sudahDipakai,
      batas: 5,
    );

    // 2. Baris horizontal unik (tanpa duplikat antar baris)
    final List<HasilCariTmdb> rekomendasi = _ambilUnik(
      responPopuler1.hasil,
      sudahDipakai,
      batas: 12,
    );
    final List<HasilCariTmdb> tren = _ambilUnik(
      responTrending.hasil,
      sudahDipakai,
      batas: 12,
    );
    final List<HasilCariTmdb> sedangTayang = _ambilUnik(
      responSedangTayang.hasil,
      sudahDipakai,
      batas: 12,
    );
    final List<HasilCariTmdb> topRated = _ambilUnik(
      responTopRated.hasil,
      sudahDipakai,
      batas: 12,
    );

    // 3. Cuplikan vertikal di paling bawah (5 film unik dari halaman populer berikutnya)
    final List<HasilCariTmdb> cuplikanVertikal = _ambilUnik(
      [...responPopuler2.hasil, ...responPopuler1.hasil, ...responTopRated.hasil],
      sudahDipakai,
      batas: _batasCuplikanVertikal,
    );

    setState(() {
      _sedangMemuatKatalog = false;
      _daftarHero = hero;
      _daftarRekomendasi = rekomendasi;
      _daftarTren = tren;
      _daftarSedangTayang = sedangTayang;
      _daftarTopRated = topRated;
      _daftarCuplikanVertikal = cuplikanVertikal;
      _indeksHero = 0;
      _pesanErrorKatalog = semuaKosong
          ? (responTrending.pesanError ??
              responPopuler1.pesanError ??
              'Gagal memuat katalog film dari TMDB.')
          : null;
    });

    if (_heroController.hasClients && hero.isNotEmpty) {
      final int awalSesuai = _halamanAwalHero - (_halamanAwalHero % hero.length);
      _heroController.jumpToPage(awalSesuai);
    }
  }

  // Membuka halaman katalog lengkap (tampilan vertikal penuh + kotak pencarian TMDB)
  Future<void> _bukaJelajahiLainnya() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final List<Film>? daftarTerbaru = await Navigator.push<List<Film>>(
      context,
      MaterialPageRoute(
        builder: (context) => _KatalogLengkapTmdbPage(
          daftarFilmAwal: _daftarFilm,
        ),
      ),
    );

    if (daftarTerbaru == null || !mounted) return;
    setState(() {
      _daftarFilm = daftarTerbaru;
      _adaPerubahan = true;
    });
  }

  // Memuat hasil pencarian TMDB per halaman
  Future<void> _muatHasilCari({required bool reset}) async {
    if (_kataKunciAktif.isEmpty) return;
    final int urutanIni = reset ? ++_urutanCari : _urutanCari;

    if (reset) {
      setState(() {
        _sedangMencari = true;
        _pesanErrorCari = null;
        _halamanCari = 1;
        _masihAdaHalamanCari = false;
      });
    } else {
      if (_sedangMuatBerikutnya || !_masihAdaHalamanCari) return;
      setState(() {
        _sedangMuatBerikutnya = true;
      });
    }

    final int halamanTujuan = reset ? 1 : _halamanCari + 1;
    final ResponCariTmdb respon =
        await _tmdbService.cariFilm(_kataKunciAktif, page: halamanTujuan);

    // Abaikan respon lama jika pengguna sudah mengetik kata kunci baru
    if (!mounted || urutanIni != _urutanCari) return;
    setState(() {
      _sedangMencari = false;
      _sedangMuatBerikutnya = false;
      if (reset) {
        _hasilCari = respon.hasil;
        _pesanErrorCari = respon.pesanError;
      } else if (respon.hasil.isNotEmpty) {
        _hasilCari = [..._hasilCari, ...respon.hasil];
      }
      if (respon.hasil.isNotEmpty) {
        _halamanCari = halamanTujuan;
        _masihAdaHalamanCari = respon.masihAdaHalaman;
      } else if (!reset) {
        _masihAdaHalamanCari = false;
      }
    });
  }

  // Membuka mode pencarian di AppBar
  void _bukaModeCari() {
    setState(() {
      _modeCari = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _cariFocusNode.requestFocus();
      }
    });
  }

  // Menutup mode pencarian dan kembali ke tampilan Untuk Kamu
  void _tutupModeCari() {
    _debounceCari?.cancel();
    _cariController.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _modeCari = false;
      _teksPencarian = '';
      _kataKunciAktif = '';
      _hasilCari = [];
      _pesanErrorCari = null;
      _sedangMencari = false;
      _sedangMuatBerikutnya = false;
      _masihAdaHalamanCari = false;
    });
  }

  // Menjalankan pencarian otomatis saat mengetik dengan jeda singkat (debounce)
  void _onUbahPencarian(String nilai) {
    _debounceCari?.cancel();
    setState(() {
      _teksPencarian = nilai;
    });

    _debounceCari = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final String bersih = nilai.trim();
      if (bersih == _kataKunciAktif) return;
      setState(() {
        _kataKunciAktif = bersih;
        if (bersih.isEmpty) {
          _hasilCari = [];
          _pesanErrorCari = null;
          _sedangMencari = false;
        }
      });
      if (bersih.isNotEmpty) {
        _muatHasilCari(reset: true);
      }
    });
  }

  // Menjalankan pencarian langsung saat menekan tombol cari di keyboard
  void _jalankanPencarian() {
    _debounceCari?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    final String bersih = _cariController.text.trim();
    setState(() {
      _teksPencarian = _cariController.text;
      _kataKunciAktif = bersih;
    });
    if (bersih.isNotEmpty) {
      _muatHasilCari(reset: true);
    }
  }

  // Memutar trailer resmi TMDB saat tombol Trailer di hero banner ditekan
  Future<void> _putarTrailerHero(HasilCariTmdb item) async {
    if (_sedangMemuatTrailerId == item.tmdbId) return;

    setState(() {
      _sedangMemuatTrailerId = item.tmdbId;
    });

    final String? trailerKey = await _tmdbService.ambilTrailerKey(item.tmdbId);
    if (!mounted) return;

    setState(() {
      _sedangMemuatTrailerId = null;
    });

    if (trailerKey == null || trailerKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Trailer untuk "${item.judul}" tidak tersedia.'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => PemutarTrailerPage(
          judul: item.judul,
          trailerKey: trailerKey,
        ),
      ),
    );
  }

  // Menambahkan film TMDB langsung ke daftar "Ingin Ditonton" lengkap poster, sinopsis, & trailer
  Future<void> _tambahKeDaftar(HasilCariTmdb item) async {
    if (_sedangMenambahId.contains(item.tmdbId)) return;

    setState(() {
      _sedangMenambahId.add(item.tmdbId);
    });

    final String? trailerKey = await _tmdbService.ambilTrailerKey(item.tmdbId);
    if (!mounted) return;

    final Film filmBaru = Film(
      id: '${DateTime.now().millisecondsSinceEpoch}-${item.tmdbId}',
      judul: item.judul,
      genre: item.genre,
      tahunRilis: item.tahunRilis ?? DateTime.now().year,
      status: Film.statusInginDitonton,
      rating: 0,
      posterUrl: item.posterUrl,
      sinopsis: item.sinopsis,
      trailerKey: trailerKey ?? '',
      tmdbId: item.tmdbId,
      backdropUrl: item.backdropUrl,
    );

    setState(() {
      _sedangMenambahId.remove(item.tmdbId);
      _daftarFilm.add(filmBaru);
      _adaPerubahan = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${item.judul}" ditambahkan ke Ingin Ditonton.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Menghapus film dari daftar saat ikon checklist ditekan (dengan AlertDialog konfirmasi)
  Future<void> _hapusDariDaftar(Film filmTersimpan) async {
    final bool? setuju = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Film'),
          content: Text(
            'Yakin ingin menghapus "${filmTersimpan.judul}" dari daftar?',
          ),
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

    if (setuju != true || !mounted) return;

    setState(() {
      _daftarFilm = _daftarFilm.where((f) => f.id != filmTersimpan.id).toList();
      _adaPerubahan = true;
    });
  }

  // Membuka halaman detail film TMDB yang saling terhubung
  Future<void> _bukaDetailPratinjau(
    HasilCariTmdb item, {
    required String heroTag,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final Film? filmTersimpan = _cariFilmTersimpan(item);
    final Film filmYangDibuka = filmTersimpan ??
        Film(
          id: 'preview-${item.tmdbId}',
          judul: item.judul,
          genre: item.genre,
          tahunRilis: item.tahunRilis ?? DateTime.now().year,
          status: Film.statusInginDitonton,
          rating: 0,
          posterUrl: item.posterUrl,
          sinopsis: item.sinopsis,
          tmdbId: item.tmdbId,
          backdropUrl: item.backdropUrl,
        );

    await Navigator.push<void>(
      context,
      SlideBackPageRoute(
        builder: (context) => DetailFilmPage(
          film: filmYangDibuka,
          daftarFilmAwal: _daftarFilm,
          modePratinjau: true,
          sudahDiDaftar: filmTersimpan != null,
          heroTag: item.posterUrl.isNotEmpty ? heroTag : null,
          onDaftarDiperbarui: (daftarTerbaru) {
            if (!mounted) return;
            setState(() {
              _daftarFilm = daftarTerbaru;
              _adaPerubahan = true;
            });
          },
        ),
      ),
    );
  }

  // Tombol ikon bulat (+ untuk tambah, checklist hijau jika sudah tersimpan)
  Widget _buildTombolIkonAksi(
    HasilCariTmdb item, {
    double ukuran = 34,
    double ukuranIkon = 18,
  }) {
    final Film? filmTersimpan = _cariFilmTersimpan(item);
    final bool sudahTersimpan = filmTersimpan != null;
    final bool sedangMenambah = _sedangMenambahId.contains(item.tmdbId);

    return Material(
      color: sudahTersimpan
          ? const Color(0xE61F3829)
          : const Color(0xCC14141C),
      shape: CircleBorder(
        side: BorderSide(
          color: sudahTersimpan ? const Color(0xFF4ADE80) : Colors.white30,
          width: 1.2,
        ),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: sedangMenambah
            ? null
            : () {
                if (sudahTersimpan) {
                  _hapusDariDaftar(filmTersimpan);
                } else {
                  _tambahKeDaftar(item);
                }
              },
        child: SizedBox(
          width: ukuran,
          height: ukuran,
          child: Center(
            child: sedangMenambah
                ? SizedBox(
                    width: ukuranIkon - 3,
                    height: ukuranIkon - 3,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    sudahTersimpan ? Icons.check : Icons.add,
                    size: ukuranIkon,
                    color: sudahTersimpan
                        ? const Color(0xFF4ADE80)
                        : Colors.white,
                  ),
          ),
        ),
      ),
    );
  }

  // Poster fallback saat gambar tidak tersedia atau offline
  Widget _buildPosterFallback({double? width, double? height}) {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFF23232E),
      child: const Center(
        child: Icon(Icons.movie_outlined, color: Colors.white38, size: 32),
      ),
    );
  }

  // Hero carousel poster besar dengan tombol Trailer & Simpan/Tersimpan
  Widget _buildHeroCarousel(List<HasilCariTmdb> daftarHero) {
    if (daftarHero.isEmpty) return const SizedBox.shrink();

    final double tinggiLayar = MediaQuery.of(context).size.height;
    final double tinggiHero = (tinggiLayar * 0.54).clamp(380.0, 470.0);

    return Column(
      children: [
        SizedBox(
          height: tinggiHero,
          child: PageView.builder(
            controller: _heroController,
            onPageChanged: (index) {
              setState(() {
                _indeksHero = index % daftarHero.length;
              });
            },
            itemBuilder: (context, index) {
              final int indeksAsli = index % daftarHero.length;
              final HasilCariTmdb item = daftarHero[indeksAsli];
              final String tagHero = 'hero-banner-$index-${item.tmdbId}';
              final Film? filmTersimpan = _cariFilmTersimpan(item);
              final bool sudahTersimpan = filmTersimpan != null;
              final bool sedangMenambah = _sedangMenambahId.contains(item.tmdbId);
              final bool sedangMuatTrailer =
                  _sedangMemuatTrailerId == item.tmdbId;

              final List<String> bagianMeta = [
                if (item.tahunRilis != null) item.tahunRilis.toString(),
                ...item.genre
                    .split(',')
                    .map((g) => g.trim())
                    .where((g) => g.isNotEmpty),
              ];
              final String teksMeta = bagianMeta.join('  •  ');

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Poster utama (tap untuk membuka detail film)
                      InkWell(
                        onTap: () => _bukaDetailPratinjau(
                          item,
                          heroTag: tagHero,
                        ),
                        child: item.posterUrl.isNotEmpty
                            ? Hero(
                                tag: tagHero,
                                child: Image.network(
                                  item.posterUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      _buildPosterFallback(),
                                ),
                              )
                            : _buildPosterFallback(),
                      ),

                      // Gradien gelap di bagian bawah agar judul & tombol jelas terbaca
                      const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0.42, 0.74, 1.0],
                              colors: [
                                Colors.transparent,
                                Color(0xCC0D0D12),
                                Color(0xFA0D0D12),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Judul, metadata genre/tahun, dan 2 tombol aksi (Trailer & Simpan)
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => _bukaDetailPratinjau(
                                item,
                                heroTag: tagHero,
                              ),
                              child: Text(
                                item.judul,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.2,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            if (teksMeta.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                teksMeta,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                // Tombol Trailer (memutar trailer resmi)
                                Expanded(
                                  child: SizedBox(
                                    height: 42,
                                    child: ElevatedButton.icon(
                                      onPressed: sedangMuatTrailer
                                          ? null
                                          : () => _putarTrailerHero(item),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: Colors.black,
                                        disabledBackgroundColor: Colors.white70,
                                        disabledForegroundColor: Colors.black54,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      icon: sedangMuatTrailer
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.black,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.play_arrow_rounded,
                                              size: 24,
                                            ),
                                      label: const Text(
                                        'Trailer',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                // Tombol Simpan (+ tambah ke Ingin Ditonton / checklist jika tersimpan)
                                Expanded(
                                  child: SizedBox(
                                    height: 42,
                                    child: ElevatedButton.icon(
                                      onPressed: sedangMenambah
                                          ? null
                                          : () {
                                              if (sudahTersimpan) {
                                                _hapusDariDaftar(filmTersimpan);
                                              } else {
                                                _tambahKeDaftar(item);
                                              }
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: sudahTersimpan
                                            ? const Color(0xCC1F3829)
                                            : const Color(0xCC2C2C36),
                                        foregroundColor: sudahTersimpan
                                            ? const Color(0xFF4ADE80)
                                            : Colors.white,
                                        elevation: 0,
                                        side: BorderSide(
                                          color: sudahTersimpan
                                              ? const Color(0xFF4ADE80)
                                              : Colors.white24,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      icon: sedangMenambah
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Icon(
                                              sudahTersimpan
                                                  ? Icons.check
                                                  : Icons.add,
                                              size: 20,
                                            ),
                                      label: Text(
                                        sudahTersimpan
                                            ? 'Tersimpan'
                                            : 'Simpan',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        // Indikator halaman hero banner
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(daftarHero.length, (index) {
            final bool aktif = index == _indeksHero;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: aktif ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: aktif ? Colors.white : Colors.white24,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  // Satu baris kategori horizontal berisi kartu poster film TMDB (tanpa badge lingkaran)
  Widget _buildBarisKategori({
    required String judulSection,
    required String heroPrefix,
    required List<HasilCariTmdb> daftar,
  }) {
    if (daftar.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
          child: Text(
            judulSection,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        SizedBox(
          height: 206,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemBuilder: (context, index) {
              final HasilCariTmdb item = daftar[index % daftar.length];
              final String tagHero = '$heroPrefix-$index-${item.tmdbId}';

              return Padding(
                padding: const EdgeInsets.only(right: 11),
                child: SizedBox(
                  width: 116,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 116,
                        height: 168,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => _bukaDetailPratinjau(
                                      item,
                                      heroTag: tagHero,
                                    ),
                                    child: item.posterUrl.isNotEmpty
                                        ? Hero(
                                            tag: tagHero,
                                            child: Image.network(
                                              item.posterUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (
                                                context,
                                                error,
                                                stackTrace,
                                              ) =>
                                                  _buildPosterFallback(),
                                            ),
                                          )
                                        : _buildPosterFallback(),
                                  ),
                                ),
                              ),
                            ),
                            // Tombol cepat + / checklist di pojok kanan atas poster
                            Positioned(
                              top: 6,
                              right: 6,
                              child: _buildTombolIkonAksi(
                                item,
                                ukuran: 30,
                                ukuranIkon: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.judul,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(String teks) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF23232E),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 11, color: Colors.white70),
      ),
    );
  }

  // Kartu vertikal untuk cuplikan daftar bawah & hasil pencarian TMDB
  Widget _buildKartuVertikal(
    HasilCariTmdb item, {
    required String heroPrefix,
  }) {
    final String tagHero = '$heroPrefix-${item.tmdbId}';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _bukaDetailPratinjau(item, heroTag: tagHero),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: item.posterUrl.isNotEmpty
                    ? Hero(
                        tag: tagHero,
                        child: Image.network(
                          item.posterUrl,
                          width: 64,
                          height: 94,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              _buildPosterFallback(width: 64, height: 94),
                        ),
                      )
                    : _buildPosterFallback(width: 64, height: 94),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _buildBadge(item.genre),
                        if (item.tahunRilis != null)
                          _buildBadge(item.tahunRilis.toString()),
                      ],
                    ),
                    if (item.sinopsis.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.sinopsis,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _buildTombolIkonAksi(item, ukuran: 38, ukuranIkon: 20),
            ],
          ),
        ),
      ),
    );
  }

  // Kartu error / fallback offline dengan tombol Coba Lagi
  Widget _buildKartuError(String pesan, VoidCallback onCobaLagi) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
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
                  pesan,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: onCobaLagi,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Konten utama halaman Untuk Kamu (hero + kategori unik + cuplikan vertikal + tombol Jelajahi Lainnya)
  Widget _buildKontenUntukKamu() {
    if (_sedangMemuatKatalog) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pesanErrorKatalog != null) {
      return _buildKartuError(_pesanErrorKatalog!, _muatKatalogUntukKamu);
    }

    return RefreshIndicator(
      onRefresh: _muatKatalogUntukKamu,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 10, bottom: 24),
        children: [
          _buildHeroCarousel(_daftarHero),
          _buildBarisKategori(
            judulSection: 'Rekomendasi Untukmu',
            heroPrefix: 'rekomendasi',
            daftar: _daftarRekomendasi,
          ),
          _buildBarisKategori(
            judulSection: 'Sedang Tren',
            heroPrefix: 'trending',
            daftar: _daftarTren,
          ),
          _buildBarisKategori(
            judulSection: 'Sedang Tayang',
            heroPrefix: 'tayang',
            daftar: _daftarSedangTayang,
          ),
          _buildBarisKategori(
            judulSection: 'Rating Tertinggi',
            heroPrefix: 'toprated',
            daftar: _daftarTopRated,
          ),
          // Cuplikan beberapa film vertikal di paling bawah, diikuti tombol Jelajahi Lainnya
          if (_daftarCuplikanVertikal.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 22, 16, 12),
              child: Text(
                'Pilihan Lainnya',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _daftarCuplikanVertikal.length,
              itemBuilder: (context, index) {
                return _buildKartuVertikal(
                  _daftarCuplikanVertikal[index],
                  heroPrefix: 'cuplikan-vertikal',
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _bukaJelajahiLainnya,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Jelajahi Lainnya'),
                ),
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 22, 16, 8),
            child: Text(
              'This product uses the TMDB API but is not endorsed or certified by TMDB.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.white38),
            ),
          ),
        ],
      ),
    );
  }

  // Konten hasil pencarian TMDB saat kata kunci aktif di AppBar
  Widget _buildKontenHasilCari() {
    if (_sedangMencari) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pesanErrorCari != null && _hasilCari.isEmpty) {
      return _buildKartuError(
        _pesanErrorCari!,
        () => _muatHasilCari(reset: true),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _muatHasilCari(reset: true),
      child: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        itemCount: _hasilCari.length + 1,
        itemBuilder: (context, index) {
          if (index == _hasilCari.length) {
            return Column(
              children: [
                if (_masihAdaHalamanCari) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _sedangMuatBerikutnya
                          ? null
                          : () => _muatHasilCari(reset: false),
                      icon: _sedangMuatBerikutnya
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.expand_more),
                      label: Text(
                        _sedangMuatBerikutnya
                            ? 'Memuat...'
                            : 'Muat Lebih Banyak',
                      ),
                    ),
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.only(top: 14, bottom: 8),
                  child: Text(
                    'This product uses the TMDB API but is not endorsed or certified by TMDB.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                ),
              ],
            );
          }
          return _buildKartuVertikal(
            _hasilCari[index],
            heroPrefix: 'cari-tmdb',
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool tampilkanHasilCari = _modeCari && _kataKunciAktif.isNotEmpty;

    // Kembalikan daftar terbaru bila ada perubahan saat kembali ke form/daftar
    return PopScope<List<Film>>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_modeCari) {
          _tutupModeCari();
          return;
        }
        Navigator.pop(context, _adaPerubahan ? _daftarFilm : null);
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: _modeCari
              ? TextField(
                  controller: _cariController,
                  focusNode: _cariFocusNode,
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                  textInputAction: TextInputAction.search,
                  onChanged: _onUbahPencarian,
                  onSubmitted: (_) => _jalankanPencarian(),
                  decoration: const InputDecoration(
                    hintText: 'Cari film di TMDB...',
                    hintStyle: TextStyle(fontSize: 14, color: Colors.white38),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                )
              : const Text(
                  'Untuk Kamu',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
          actions: [
            if (_modeCari)
              IconButton(
                onPressed: _teksPencarian.isNotEmpty
                    ? () {
                        _cariController.clear();
                        _onUbahPencarian('');
                      }
                    : _tutupModeCari,
                icon: const Icon(Icons.close),
                tooltip: _teksPencarian.isNotEmpty
                    ? 'Hapus pencarian'
                    : 'Tutup pencarian',
              )
            else
              IconButton(
                onPressed: _bukaModeCari,
                icon: const Icon(Icons.search),
                tooltip: 'Cari film di TMDB',
              ),
          ],
        ),
        body: tampilkanHasilCari
            ? _buildKontenHasilCari()
            : _buildKontenUntukKamu(),
      ),
    );
  }
}

// Halaman Jelajahi Lainnya: tampilan daftar vertikal penuh + kotak pencarian TMDB & pagination
class _KatalogLengkapTmdbPage extends StatefulWidget {
  final List<Film> daftarFilmAwal;

  const _KatalogLengkapTmdbPage({
    required this.daftarFilmAwal,
  });

  @override
  State<_KatalogLengkapTmdbPage> createState() =>
      _KatalogLengkapTmdbPageState();
}

class _KatalogLengkapTmdbPageState extends State<_KatalogLengkapTmdbPage> {
  final TmdbService _tmdbService = TmdbService();
  final TextEditingController _cariController = TextEditingController();

  late List<Film> _daftarFilm;
  bool _adaPerubahan = false;

  String _kataKunciAktif = '';
  String _teksPencarian = '';
  Timer? _debounceCari;
  int _urutanMuat = 0;
  int _halamanSaatIni = 1;
  bool _masihAdaHalaman = false;
  bool _sedangMemuat = true;
  bool _sedangMuatBerikutnya = false;
  List<HasilCariTmdb> _daftarTmdb = [];
  String? _pesanError;
  final Set<int> _sedangMenambahId = {};

  @override
  void initState() {
    super.initState();
    _daftarFilm = [...widget.daftarFilmAwal];
    _muatDaftarTmdb(reset: true);
  }

  @override
  void dispose() {
    _debounceCari?.cancel();
    _cariController.dispose();
    super.dispose();
  }

  Film? _cariFilmTersimpan(HasilCariTmdb item) {
    final String judulKecil = item.judul.toLowerCase();
    for (final film in _daftarFilm) {
      if ((item.tmdbId > 0 && film.tmdbId == item.tmdbId) ||
          film.judul.toLowerCase() == judulKecil) {
        return film;
      }
    }
    return null;
  }

  // Memuat film TMDB per halaman (hasil pencarian atau katalog populer lengkap)
  Future<void> _muatDaftarTmdb({required bool reset}) async {
    final int urutanIni = reset ? ++_urutanMuat : _urutanMuat;

    if (reset) {
      setState(() {
        _sedangMemuat = true;
        _pesanError = null;
        _halamanSaatIni = 1;
        _masihAdaHalaman = false;
      });
    } else {
      if (_sedangMuatBerikutnya || !_masihAdaHalaman) return;
      setState(() {
        _sedangMuatBerikutnya = true;
      });
    }

    final int halamanTujuan = reset ? 1 : _halamanSaatIni + 1;
    final ResponCariTmdb respon = _kataKunciAktif.isNotEmpty
        ? await _tmdbService.cariFilm(_kataKunciAktif, page: halamanTujuan)
        : await _tmdbService.ambilFilmPopuler(page: halamanTujuan);

    if (!mounted || urutanIni != _urutanMuat) return;
    setState(() {
      _sedangMemuat = false;
      _sedangMuatBerikutnya = false;
      if (reset) {
        _daftarTmdb = respon.hasil;
        _pesanError = respon.pesanError;
      } else if (respon.hasil.isNotEmpty) {
        final Set<int> idSudahAda = _daftarTmdb.map((e) => e.tmdbId).toSet();
        final List<HasilCariTmdb> tambahan = respon.hasil
            .where((item) => !idSudahAda.contains(item.tmdbId))
            .toList();
        _daftarTmdb = [..._daftarTmdb, ...tambahan];
      }
      if (respon.hasil.isNotEmpty) {
        _halamanSaatIni = halamanTujuan;
        _masihAdaHalaman = respon.masihAdaHalaman;
      } else if (!reset) {
        _masihAdaHalaman = false;
      }
    });
  }

  void _onUbahPencarian(String nilai) {
    _debounceCari?.cancel();
    setState(() {
      _teksPencarian = nilai;
    });

    _debounceCari = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final String bersih = nilai.trim();
      if (bersih == _kataKunciAktif) return;
      setState(() {
        _kataKunciAktif = bersih;
      });
      _muatDaftarTmdb(reset: true);
    });
  }

  void _jalankanPencarian() {
    _debounceCari?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    final String bersih = _cariController.text.trim();
    setState(() {
      _teksPencarian = _cariController.text;
      _kataKunciAktif = bersih;
    });
    _muatDaftarTmdb(reset: true);
  }

  void _hapusPencarian() {
    _debounceCari?.cancel();
    _cariController.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    final bool perluMuatUlang = _kataKunciAktif.isNotEmpty;
    setState(() {
      _teksPencarian = '';
      _kataKunciAktif = '';
    });
    if (perluMuatUlang) {
      _muatDaftarTmdb(reset: true);
    }
  }

  Future<void> _tambahKeDaftar(HasilCariTmdb item) async {
    if (_sedangMenambahId.contains(item.tmdbId)) return;

    setState(() {
      _sedangMenambahId.add(item.tmdbId);
    });

    final String? trailerKey = await _tmdbService.ambilTrailerKey(item.tmdbId);
    if (!mounted) return;

    final Film filmBaru = Film(
      id: '${DateTime.now().millisecondsSinceEpoch}-${item.tmdbId}',
      judul: item.judul,
      genre: item.genre,
      tahunRilis: item.tahunRilis ?? DateTime.now().year,
      status: Film.statusInginDitonton,
      rating: 0,
      posterUrl: item.posterUrl,
      sinopsis: item.sinopsis,
      trailerKey: trailerKey ?? '',
      tmdbId: item.tmdbId,
      backdropUrl: item.backdropUrl,
    );

    setState(() {
      _sedangMenambahId.remove(item.tmdbId);
      _daftarFilm.add(filmBaru);
      _adaPerubahan = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${item.judul}" ditambahkan ke Ingin Ditonton.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _hapusDariDaftar(Film filmTersimpan) async {
    final bool? setuju = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Film'),
          content: Text(
            'Yakin ingin menghapus "${filmTersimpan.judul}" dari daftar?',
          ),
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

    if (setuju != true || !mounted) return;

    setState(() {
      _daftarFilm = _daftarFilm.where((f) => f.id != filmTersimpan.id).toList();
      _adaPerubahan = true;
    });
  }

  Future<void> _bukaDetailPratinjau(HasilCariTmdb item) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final Film? filmTersimpan = _cariFilmTersimpan(item);
    final Film filmYangDibuka = filmTersimpan ??
        Film(
          id: 'preview-${item.tmdbId}',
          judul: item.judul,
          genre: item.genre,
          tahunRilis: item.tahunRilis ?? DateTime.now().year,
          status: Film.statusInginDitonton,
          rating: 0,
          posterUrl: item.posterUrl,
          sinopsis: item.sinopsis,
          tmdbId: item.tmdbId,
          backdropUrl: item.backdropUrl,
        );

    await Navigator.push<void>(
      context,
      SlideBackPageRoute(
        builder: (context) => DetailFilmPage(
          film: filmYangDibuka,
          daftarFilmAwal: _daftarFilm,
          modePratinjau: true,
          sudahDiDaftar: filmTersimpan != null,
          heroTag: item.posterUrl.isNotEmpty
              ? 'katalog-lengkap-${item.tmdbId}'
              : null,
          onDaftarDiperbarui: (daftarTerbaru) {
            if (!mounted) return;
            setState(() {
              _daftarFilm = daftarTerbaru;
              _adaPerubahan = true;
            });
          },
        ),
      ),
    );
  }

  Widget _buildBadge(String teks) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF23232E),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: const TextStyle(fontSize: 11, color: Colors.white70),
      ),
    );
  }

  Widget _buildKartuFilm(HasilCariTmdb item) {
    final Film? filmTersimpan = _cariFilmTersimpan(item);
    final bool sudahTersimpan = filmTersimpan != null;
    final bool sedangMenambah = _sedangMenambahId.contains(item.tmdbId);

    final Widget posterFallback = Container(
      width: 64,
      height: 94,
      color: const Color(0xFF23232E),
      child: const Icon(Icons.movie_outlined, color: Colors.white38),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _bukaDetailPratinjau(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: item.posterUrl.isNotEmpty
                    ? Hero(
                        tag: 'katalog-lengkap-${item.tmdbId}',
                        child: Image.network(
                          item.posterUrl,
                          width: 64,
                          height: 94,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              posterFallback,
                        ),
                      )
                    : posterFallback,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _buildBadge(item.genre),
                        if (item.tahunRilis != null)
                          _buildBadge(item.tahunRilis.toString()),
                      ],
                    ),
                    if (item.sinopsis.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.sinopsis,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white60,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: sudahTersimpan
                    ? const Color(0xE61F3829)
                    : const Color(0xCC14141C),
                shape: CircleBorder(
                  side: BorderSide(
                    color: sudahTersimpan
                        ? const Color(0xFF4ADE80)
                        : Colors.white30,
                    width: 1.2,
                  ),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: sedangMenambah
                      ? null
                      : () {
                          if (sudahTersimpan) {
                            _hapusDariDaftar(filmTersimpan);
                          } else {
                            _tambahKeDaftar(item);
                          }
                        },
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Center(
                      child: sedangMenambah
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              sudahTersimpan ? Icons.check : Icons.add,
                              size: 20,
                              color: sudahTersimpan
                                  ? const Color(0xFF4ADE80)
                                  : Colors.white,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<List<Film>>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, _adaPerubahan ? _daftarFilm : null);
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: const Text(
            'Jelajahi Film',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        body: Column(
          children: [
            // Kotak pencarian semua film TMDB
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                controller: _cariController,
                style: const TextStyle(fontSize: 13.5, color: Colors.white),
                textInputAction: TextInputAction.search,
                onChanged: _onUbahPencarian,
                onSubmitted: (_) => _jalankanPencarian(),
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                decoration: InputDecoration(
                  hintText: 'Cari semua film di TMDB...',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: Colors.white38,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 38,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 18,
                    color: Colors.white54,
                  ),
                  suffixIcon: _teksPencarian.isNotEmpty
                      ? IconButton(
                          onPressed: _hapusPencarian,
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.close,
                            size: 17,
                            color: Colors.white54,
                          ),
                          tooltip: 'Hapus pencarian',
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: _sedangMemuat
                  ? const Center(child: CircularProgressIndicator())
                  : _pesanError != null && _daftarTmdb.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Card(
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
                                      _pesanError!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          _muatDaftarTmdb(reset: true),
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Coba Lagi'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => _muatDaftarTmdb(reset: true),
                          child: ListView.builder(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: _daftarTmdb.length + 1,
                            itemBuilder: (context, index) {
                              if (index == _daftarTmdb.length) {
                                return Column(
                                  children: [
                                    if (_masihAdaHalaman) ...[
                                      const SizedBox(height: 4),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: _sedangMuatBerikutnya
                                              ? null
                                              : () =>
                                                  _muatDaftarTmdb(reset: false),
                                          icon: _sedangMuatBerikutnya
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                )
                                              : const Icon(Icons.expand_more),
                                          label: Text(
                                            _sedangMuatBerikutnya
                                                ? 'Memuat...'
                                                : 'Muat Lebih Banyak',
                                          ),
                                        ),
                                      ),
                                    ],
                                    const Padding(
                                      padding:
                                          EdgeInsets.only(top: 14, bottom: 8),
                                      child: Text(
                                        'This product uses the TMDB API but is not endorsed or certified by TMDB.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.white38,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return _buildKartuFilm(_daftarTmdb[index]);
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
