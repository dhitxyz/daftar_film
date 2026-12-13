import 'package:flutter/material.dart';
import '../models/film.dart';
import '../services/tmdb_service.dart';
import '../widgets/modal_detail_aktor.dart';
import '../widgets/rating_bintang.dart';
import '../widgets/skor_lingkaran.dart';
import '../widgets/slide_back_route.dart';
import 'form_film_page.dart';
import 'pemutar_trailer_page.dart';
import 'ulasan_film_page.dart';

// Halaman detail film bergaya TMDB yang saling terhubung (bisa buka detail film serupa terus-menerus)
class DetailFilmPage extends StatefulWidget {
  final Film film;
  // Salinan daftar film tersimpan agar tambah, ubah, dan hapus di kedalaman mana pun tetap sinkron
  final List<Film> daftarFilmAwal;
  // Jika true berarti dibuka dari Jelajah TMDB atau dari daftar "Jika Anda Menyukai Ini"
  final bool modePratinjau;
  final bool sudahDiDaftar;
  // Tag opsional untuk animasi Hero transisi poster dari halaman sebelumnya
  final String? heroTag;
  // Callback sinkronisasi daftar secara langsung agar gestur geser-kembali native tetap aktif
  final ValueChanged<List<Film>>? onDaftarDiperbarui;

  const DetailFilmPage({
    super.key,
    required this.film,
    required this.daftarFilmAwal,
    this.modePratinjau = false,
    this.sudahDiDaftar = false,
    this.heroTag,
    this.onDaftarDiperbarui,
  });

  @override
  State<DetailFilmPage> createState() => _DetailFilmPageState();
}

class _DetailFilmPageState extends State<DetailFilmPage> {
  final TmdbService _tmdbService = TmdbService();
  final ScrollController _scrollController = ScrollController();

  late Film _film;
  late List<Film> _daftarFilm;
  late bool _sudahDiDaftar;
  // Menonaktifkan animasi Hero balik saat poster sudah ter-scroll keluar layar
  bool _posterTerlihat = true;

  final Set<int> _sedangMenambahRekId = {};
  bool _sedangCariTrailer = false;
  bool _sedangMuatTmdb = false;
  bool _sedangMenambahUtama = false;
  DetailTambahanTmdb? _detailTmdb;

  @override
  void initState() {
    super.initState();
    _film = widget.film;
    _daftarFilm = [...widget.daftarFilmAwal];
    _sudahDiDaftar = !widget.modePratinjau || widget.sudahDiDaftar;
    _scrollController.addListener(_cekVisibilitasPoster);
    _muatDetailTambahanTmdb();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_cekVisibilitasPoster);
    _scrollController.dispose();
    super.dispose();
  }

  // Hanya update state jika poster melewati batas terlihat agar scroll tetap ringan
  void _cekVisibilitasPoster() {
    final bool terlihat =
        _scrollController.hasClients && _scrollController.offset < 60;
    if (terlihat != _posterTerlihat) {
      setState(() {
        _posterTerlihat = terlihat;
      });
    }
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

  // Mengirim pembaruan daftar ke halaman induk secara langsung
  void _beritahuDaftarDiperbarui() {
    widget.onDaftarDiperbarui?.call(List<Film>.from(_daftarFilm));
  }

  // Memperbarui data film utama di dalam _daftarFilm bila film sudah tersimpan
  void _perbaruiFilmUtamaDiDaftar(Film filmBaru) {
    _film = filmBaru;
    if (_sudahDiDaftar) {
      final int indeks = _daftarFilm.indexWhere((f) => f.id == filmBaru.id);
      if (indeks != -1) {
        _daftarFilm[indeks] = filmBaru;
        _beritahuDaftarDiperbarui();
      }
    }
  }

  // Memuat backdrop, skor TMDB, durasi, pemeran (Cast), & film serupa khusus untuk film dari TMDB
  Future<void> _muatDetailTambahanTmdb() async {
    if (_film.tmdbId <= 0 || !_tmdbService.isApiKeyTersedia) return;

    setState(() {
      _sedangMuatTmdb = true;
    });

    final DetailTambahanTmdb? tambahan = await _tmdbService.ambilDetailTambahan(
      tmdbId: _film.tmdbId,
      judul: _film.judul,
      tahunRilis: _film.tahunRilis,
    );

    if (!mounted) return;
    setState(() {
      _detailTmdb = tambahan;
      _sedangMuatTmdb = false;

      // Simpan tmdbId & backdropUrl jika sebelumnya belum terisi
      if (tambahan != null &&
          (_film.tmdbId == 0 ||
              (_film.backdropUrl.isEmpty && tambahan.backdropUrl.isNotEmpty))) {
        final Film filmDiperbarui = _film.copyWith(
          tmdbId: _film.tmdbId == 0 ? tambahan.tmdbId : _film.tmdbId,
          backdropUrl: _film.backdropUrl.isEmpty
              ? tambahan.backdropUrl
              : _film.backdropUrl,
        );
        _perbaruiFilmUtamaDiDaftar(filmDiperbarui);
      }
    });
  }

  // Mengambil trailer resmi dari TMDB otomatis jika belum tersimpan, lalu memutarnya di aplikasi
  Future<void> _tontonTrailer() async {
    String keyTrailer = _film.trailerKey;

    if (keyTrailer.isEmpty) {
      setState(() {
        _sedangCariTrailer = true;
      });

      final ResponTrailerTmdb respon =
          await _tmdbService.cariTrailerBerdasarkanJudul(
        _film.judul,
        tahunRilis: _film.tahunRilis,
      );

      if (!mounted) return;
      setState(() {
        _sedangCariTrailer = false;
      });

      if (respon.trailerKey == null || respon.trailerKey!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              respon.pesanError ?? 'Trailer resmi belum tersedia.',
            ),
          ),
        );
        return;
      }

      // Simpan trailerKey ke objek film agar pemutaran berikutnya langsung cepat
      keyTrailer = respon.trailerKey!;
      setState(() {
        _perbaruiFilmUtamaDiDaftar(_film.copyWith(trailerKey: keyTrailer));
      });
    }

    final bool? selesaiDitonton = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PemutarTrailerPage(
          judul: _film.judul,
          trailerKey: keyTrailer,
        ),
      ),
    );

    if (selesaiDitonton != true || !mounted) return;

    // Jika trailer selesai ditonton sampai habis, otomatis ubah status ke Sudah Ditonton
    if (_film.status != Film.statusSudahDitonton) {
      setState(() {
        _perbaruiFilmUtamaDiDaftar(
          _film.copyWith(status: Film.statusSudahDitonton),
        );
      });
    }
  }

  // Menambahkan film utama yang sedang dipratinjau ke daftar film pengguna
  Future<void> _tambahFilmUtamaKeDaftar() async {
    if (_sudahDiDaftar || _sedangMenambahUtama) return;

    setState(() {
      _sedangMenambahUtama = true;
    });

    String keyTrailer = _film.trailerKey;
    if (keyTrailer.isEmpty && _film.tmdbId > 0) {
      keyTrailer = (await _tmdbService.ambilTrailerKey(_film.tmdbId)) ?? '';
    }

    if (!mounted) return;

    final Film filmSiapSimpan = _film.copyWith(
      id: '${DateTime.now().millisecondsSinceEpoch}-${_film.tmdbId}',
      trailerKey: keyTrailer,
    );

    setState(() {
      _film = filmSiapSimpan;
      _sedangMenambahUtama = false;
      _sudahDiDaftar = true;
      _daftarFilm.add(filmSiapSimpan);
    });
    _beritahuDaftarDiperbarui();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '"${filmSiapSimpan.judul}" ditambahkan ke ${filmSiapSimpan.status}.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Menambahkan salah satu film dari "Jika Anda Menyukai Ini" ke Ingin Ditonton
  Future<void> _tambahRekomendasi(HasilCariTmdb item) async {
    if (_sedangMenambahRekId.contains(item.tmdbId)) return;

    setState(() {
      _sedangMenambahRekId.add(item.tmdbId);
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
      _sedangMenambahRekId.remove(item.tmdbId);
      _daftarFilm.add(filmBaru);
    });
    _beritahuDaftarDiperbarui();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${item.judul}" ditambahkan ke Ingin Ditonton.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Menghapus film dari daftar saat tombol Tersimpan / Sudah Ada di Daftar ditekan (dengan AlertDialog konfirmasi)
  Future<void> _hapusFilmDariDaftar(
    Film filmTarget, {
    bool filmUtama = false,
  }) async {
    final bool? setuju = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Film'),
          content: Text('Yakin ingin menghapus "${filmTarget.judul}" dari daftar?'),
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
      _daftarFilm = _daftarFilm.where((f) => f.id != filmTarget.id).toList();
      if (filmUtama) {
        _sudahDiDaftar = false;
      }
    });
    _beritahuDaftarDiperbarui();
  }

  // Membuka modal profil & filmografi aktor (bisa tambah/hapus film atau lompat ke detail filmnya)
  void _bukaDetailAktor(PemeranTmdb orang) {
    if (orang.personId <= 0) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ModalDetailAktor(
        pemeran: orang,
        daftarFilm: _daftarFilm,
        onDaftarBerubah: (daftarTerbaru) {
          if (!mounted) return;
          final int indeksSaatIni =
              daftarTerbaru.indexWhere((f) => f.id == _film.id);
          setState(() {
            _daftarFilm = daftarTerbaru;
            if (indeksSaatIni != -1) {
              _film = daftarTerbaru[indeksSaatIni];
              _sudahDiDaftar = true;
            } else if (_sudahDiDaftar) {
              _sudahDiDaftar = false;
            }
          });
          _beritahuDaftarDiperbarui();
        },
        onPilihFilm: (item) => _bukaDetailRekomendasi(item),
      ),
    );
  }

  // Membuka halaman detail dari salah satu kartu "Jika Anda Menyukai Ini" secara saling terhubung
  Future<void> _bukaDetailRekomendasi(
    HasilCariTmdb item, {
    String? heroTag,
  }) async {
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
          heroTag: heroTag,
          onDaftarDiperbarui: (daftarTerbaru) {
            if (!mounted) return;
            final int indeksSaatIni =
                daftarTerbaru.indexWhere((f) => f.id == _film.id);
            setState(() {
              _daftarFilm = daftarTerbaru;
              if (indeksSaatIni != -1) {
                _film = daftarTerbaru[indeksSaatIni];
                _sudahDiDaftar = true;
              } else if (_sudahDiDaftar) {
                _sudahDiDaftar = false;
              }
            });
            _beritahuDaftarDiperbarui();
          },
        ),
      ),
    );
  }

  // Membungkus poster dengan Hero hanya saat poster masih terlihat di bagian atas layar
  Widget _bungkusHeroPoster(Widget child) {
    final String? tag = widget.heroTag;
    if (tag == null || tag.isEmpty) return child;
    return HeroMode(
      enabled: _posterTerlihat,
      child: Hero(tag: tag, child: child),
    );
  }

  // Format durasi menit menjadi contoh "2j 15m"
  String _formatDurasiMenit(int menit) {
    final int jam = menit ~/ 60;
    final int sisaMenit = menit % 60;
    if (jam <= 0) return '${sisaMenit}m';
    return '${jam}j ${sisaMenit}m';
  }

  // Helper untuk menampilkan badge metadata pada header detail
  Widget _buildChipInfo(IconData ikon, String teks) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF23232E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 14, color: Colors.white70),
          const SizedBox(width: 5),
          Text(
            teks,
            style: const TextStyle(fontSize: 12, color: Colors.white),
          ),
        ],
      ),
    );
  }

  // Helper sederhana untuk menampilkan satu baris informasi pada kartu detail
  Widget _buildBarisInfo(String label, String nilai) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 14),
          ),
          Flexible(
            child: Text(
              nilai,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Hero Header bergaya TMDB dengan gambar backdrop bergradasi ke warna Dark Cinema
  Widget _buildHeaderAlaTmdb(ColorScheme skema, bool sudahDitonton) {
    final String gambarLatar = _film.backdropUrl.isNotEmpty
        ? _film.backdropUrl
        : (_detailTmdb?.backdropUrl.isNotEmpty == true
            ? _detailTmdb!.backdropUrl
            : _film.posterUrl);
    final int durasiMenit = _detailTmdb?.durasiMenit ?? 0;

    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: skema.outline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // Gambar backdrop atau gradasi gelap Dark Cinema sebagai fallback offline
            Positioned.fill(
              child: gambarLatar.isNotEmpty
                  ? Image.network(
                      gambarLatar,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF1E1A26), Color(0xFF13131A)],
                            ),
                          ),
                        );
                      },
                    )
                  : const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1E1A26), Color(0xFF13131A)],
                        ),
                      ),
                    ),
            ),
            // Lapisan gradasi gelap agar teks judul dan metadata selalu terbaca jelas
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF0A0A0D).withValues(alpha: 0.65),
                      const Color(0xFF0A0A0D).withValues(alpha: 0.94),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Poster film atau cover placeholder gelap dengan ikon film untuk input manual
                  _bungkusHeroPoster(
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _film.posterUrl.isNotEmpty
                          ? Image.network(
                              _film.posterUrl,
                              width: 96,
                              height: 142,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  width: 96,
                                  height: 142,
                                  color: const Color(0xFF23232E),
                                  child: const Icon(
                                    Icons.movie_outlined,
                                    size: 32,
                                    color: Colors.white54,
                                  ),
                                );
                              },
                            )
                          : Container(
                              width: 96,
                              height: 142,
                              color: const Color(0xFF23232E),
                              child: const Icon(
                                Icons.movie_outlined,
                                size: 32,
                                color: Colors.white54,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: sudahDitonton
                                ? const Color(0xFF1F3829)
                                : skema.primary.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: sudahDitonton
                                  ? const Color(0xFF4ADE80)
                                  : skema.primary,
                            ),
                          ),
                          child: Text(
                            _film.status,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: sudahDitonton
                                  ? const Color(0xFF4ADE80)
                                  : Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _film.judul,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _buildChipInfo(
                              Icons.calendar_today_outlined,
                              _film.tahunRilis.toString(),
                            ),
                            _buildChipInfo(
                              Icons.category_outlined,
                              _film.genre,
                            ),
                            if (durasiMenit > 0)
                              _buildChipInfo(
                                Icons.schedule,
                                _formatDurasiMenit(durasiMenit),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Deretan kartu horizontal Pemeran Utama (Cast) yang bisa diklik untuk membuka modal aktor
  Widget _buildBagianPemeran(List<PemeranTmdb> pemeran) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Pemeran Utama',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 196,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: pemeran.length,
            itemBuilder: (context, index) {
              final orang = pemeran[index];
              return Container(
                width: 112,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF16161D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF282834)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _bukaDetailAktor(orang),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 122,
                          width: double.infinity,
                          child: orang.fotoUrl.isNotEmpty
                              ? Image.network(
                                  orang.fotoUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      _buildFotoFallback(),
                                )
                              : _buildFotoFallback(),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                orang.nama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                orang.karakter.isNotEmpty
                                    ? orang.karakter
                                    : '-',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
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
      ],
    );
  }

  Widget _buildFotoFallback() {
    return Container(
      color: const Color(0xFF23232E),
      child: const Center(
        child: Icon(Icons.person_outline, size: 34, color: Colors.white38),
      ),
    );
  }

  // Menampilkan isi lengkap satu ulasan lewat modal dari bawah (tanpa pindah halaman)
  void _tampilkanModalUlasan(UlasanTmdb ulasan) {
    final String inisial =
        ulasan.penulis.isNotEmpty ? ulasan.penulis[0].toUpperCase() : '?';
    final int bintang = ulasan.rating != null && ulasan.rating! > 0
        ? (ulasan.rating! / 2).round().clamp(1, 5)
        : 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Color(0xFF16161D),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                border: Border(top: BorderSide(color: Color(0xFF282834))),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: const Color(0xFF282834),
                                child: Text(
                                  inisial,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ulasan.penulis,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (ulasan.tanggal.isNotEmpty)
                                      Text(
                                        ulasan.tanggal,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.white54,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(sheetContext),
                                icon: const Icon(
                                  Icons.close,
                                  color: Colors.white60,
                                ),
                                tooltip: 'Tutup',
                              ),
                            ],
                          ),
                          if (bintang > 0) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                RatingBintang(
                                  rating: bintang,
                                  readOnly: true,
                                  ukuran: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${ulasan.rating!.toStringAsFixed(ulasan.rating! % 1 == 0 ? 0 : 1)}/10',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            ulasan.isi,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.55,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Membuka halaman khusus seluruh ulasan penonton ala Play Store
  void _bukaSemuaUlasan() {
    final detailTmdb = _detailTmdb;
    if (detailTmdb == null) return;

    Navigator.push<void>(
      context,
      SlideBackPageRoute(
        builder: (context) => UlasanFilmPage(
          tmdbId: detailTmdb.tmdbId,
          judulFilm: _film.judul,
          ratingTmdb: detailTmdb.ratingTmdb,
          ulasanAwal: detailTmdb.ulasan,
        ),
      ),
    );
  }

  // Deretan horizontal maksimal 3 kartu ulasan ala Play Store + kartu "Lihat semua ulasan" di ujung kanan
  Widget _buildBagianUlasan(List<UlasanTmdb> daftarUlasan) {
    final List<UlasanTmdb> ulasanPratinjau = daftarUlasan.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header bagian yang juga bisa ditekan langsung ke halaman semua ulasan
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: _bukaSemuaUlasan,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ulasan Penonton',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Icon(Icons.arrow_forward, size: 20, color: Colors.white70),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Carousel horizontal maksimal 3 kartu ulasan + kartu "Lihat semua ulasan" di paling kanan
        SizedBox(
          height: 178,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: ulasanPratinjau.length + 1,
            itemBuilder: (context, index) {
              // Item paling kanan setelah mentok: kartu "Lihat semua ulasan"
              if (index == ulasanPratinjau.length) {
                return Container(
                  width: 146,
                  decoration: BoxDecoration(
                    color: const Color(0xFF16161D),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF282834)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _bukaSemuaUlasan,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Lihat semua ulasan',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }

              final UlasanTmdb ulasan = ulasanPratinjau[index];
              final String inisial = ulasan.penulis.isNotEmpty
                  ? ulasan.penulis[0].toUpperCase()
                  : '?';
              // Konversi rating TMDB (1-10) ke 1-5 bintang agar senada dengan gaya Play Store
              final int bintang = ulasan.rating != null && ulasan.rating! > 0
                  ? (ulasan.rating! / 2).round().clamp(1, 5)
                  : 0;

              return Container(
                width: 280,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF16161D),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF282834)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _tampilkanModalUlasan(ulasan),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Baris avatar & nama penulis
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundColor: const Color(0xFF282834),
                                child: Text(
                                  inisial,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  ulasan.penulis,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Baris bintang & tanggal ala kartu ulasan Play Store
                          Row(
                            children: [
                              if (bintang > 0) ...[
                                RatingBintang(
                                  rating: bintang,
                                  readOnly: true,
                                  ukuran: 14,
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (ulasan.tanggal.isNotEmpty)
                                Text(
                                  ulasan.tanggal,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white54,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Cuplikan isi ulasan (maksimal 4 baris)
                          Expanded(
                            child: Text(
                              ulasan.isi,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // Deretan kartu horizontal "Jika Anda Menyukai Ini" yang bisa diklik ke halaman detail
  Widget _buildBagianRekomendasi(List<HasilCariTmdb> rekomendasi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Jika Anda Menyukai Ini',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 244,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: rekomendasi.length,
            itemBuilder: (context, index) {
              final item = rekomendasi[index];
              final Film? filmTersimpan = _cariFilmTersimpan(item);
              final bool sudahTersimpan = filmTersimpan != null;
              final bool sedangMenambah =
                  _sedangMenambahRekId.contains(item.tmdbId);
              final int skorPersen = (item.ratingTmdb * 10).round();
              final String rekHeroTag = 'poster-rek-${_film.id}-${item.tmdbId}';

              return Container(
                width: 132,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF16161D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF282834)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _bukaDetailRekomendasi(
                      item,
                      heroTag: item.posterUrl.isNotEmpty ? rekHeroTag : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 146,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              item.posterUrl.isNotEmpty
                                  ? Hero(
                                      tag: rekHeroTag,
                                      child: Image.network(
                                        item.posterUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                          return Container(
                                            color: const Color(0xFF23232E),
                                            child: const Icon(
                                              Icons.movie_outlined,
                                              color: Colors.white38,
                                            ),
                                          );
                                        },
                                      ),
                                    )
                                  : Container(
                                      color: const Color(0xFF23232E),
                                      child: const Icon(
                                        Icons.movie_outlined,
                                        color: Colors.white38,
                                      ),
                                    ),
                              if (skorPersen > 0)
                                Positioned(
                                  left: 6,
                                  bottom: 6,
                                  child: SkorLingkaran(
                                    persen: skorPersen,
                                    ukuran: 34,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.judul,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const Spacer(),
                                SizedBox(
                                  width: double.infinity,
                                  child: sudahTersimpan
                                      ? TextButton.icon(
                                          onPressed: () =>
                                              _hapusFilmDariDaftar(filmTersimpan),
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                            foregroundColor:
                                                const Color(0xFF4ADE80),
                                          ),
                                          icon: const Icon(
                                            Icons.check,
                                            size: 14,
                                          ),
                                          label: const Text(
                                            'Tersimpan',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        )
                                      : TextButton.icon(
                                          onPressed: sedangMenambah
                                              ? null
                                              : () => _tambahRekomendasi(item),
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                          ),
                                          icon: Icon(
                                            sedangMenambah
                                                ? Icons.hourglass_top
                                                : Icons.add,
                                            size: 14,
                                          ),
                                          label: Text(
                                            sedangMenambah
                                                ? 'Simpan...'
                                                : 'Tambah',
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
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
      ],
    );
  }

  // Membuka FormFilmPage mode ubah untuk menyunting data film ini
  Future<void> _bukaFormUbah() async {
    final Film? filmDiubah = await Navigator.push<Film>(
      context,
      SlideBackPageRoute(
        builder: (context) => FormFilmPage(film: _film),
      ),
    );

    if (filmDiubah == null || !mounted) return;
    setState(() {
      _perbaruiFilmUtamaDiDaftar(filmDiubah);
    });
  }

  // Mengubah status film langsung antara Ingin Ditonton dan Sudah Ditonton dari menu titik tiga
  void _ubahStatusFilmUtama() {
    final String statusLama = _film.status;
    final String statusBaru = statusLama == Film.statusInginDitonton
        ? Film.statusSudahDitonton
        : Film.statusInginDitonton;
    setState(() {
      _perbaruiFilmUtamaDiDaftar(_film.copyWith(status: statusBaru));
    });
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('"${_film.judul}" dipindahkan ke $statusBaru.'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'Batalkan',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              _perbaruiFilmUtamaDiDaftar(_film.copyWith(status: statusLama));
            });
          },
        ),
      ),
    );
  }

  // Menghapus film utama dari menu titik tiga (kembali ke daftar jika bukan mode pratinjau)
  Future<void> _hapusFilmUtamaDariMenu() async {
    await _hapusFilmDariDaftar(_film, filmUtama: true);
    if (!mounted) return;
    if (!_sudahDiDaftar && !widget.modePratinjau) {
      Navigator.pop(context);
    }
  }

  // Menampilkan bottom sheet aksi film (Ubah, Pindah Status, Hapus) bergaya polos minimalis
  void _tampilkanMenuAksiFilm() {
    final bool sudahDitonton = _film.status == Film.statusSudahDitonton;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1C20),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle kecil di atas bottom sheet
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildItemMenuSheet(
                  label: 'Ubah film',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _bukaFormUbah();
                  },
                ),
                _buildItemMenuSheet(
                  label: sudahDitonton
                      ? 'Pindah ke ${Film.statusInginDitonton}'
                      : 'Tandai ${Film.statusSudahDitonton}',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _ubahStatusFilmUtama();
                  },
                ),
                _buildItemMenuSheet(
                  label: 'Hapus film',
                  warnaTeks: const Color(0xFFFF4D5A),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _hapusFilmUtamaDariMenu();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Satu baris teks polos rata kiri tanpa kotak/ikon di dalam bottom sheet
  Widget _buildItemMenuSheet({
    required String label,
    Color warnaTeks = Colors.white,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            color: warnaTeks,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme skema = Theme.of(context).colorScheme;
    final bool sudahDitonton = _film.status == Film.statusSudahDitonton;
    final String teksRating = _film.rating == 0
        ? 'Belum dinilai'
        : '${_film.rating} / 5';

    // Gunakan skor TMDB bila tersedia, atau konversi rating pribadi (1-5 -> 20%-100%)
    final double skorTmdb = _detailTmdb?.ratingTmdb ?? 0;
    final int persenSkor = skorTmdb > 0
        ? (skorTmdb * 10).round()
        : (_film.rating * 20);
    final String labelSkor = skorTmdb > 0 ? 'Skor\nTMDB' : 'Skor\nAnda';

    // Tanpa PopScope(canPop: false) agar gestur geser-kembali native menampilkan halaman sebelumnya di belakang
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Film'),
        actions: [
          if (_sudahDiDaftar)
            IconButton(
              onPressed: _tampilkanMenuAksiFilm,
              icon: const Icon(Icons.more_vert),
              tooltip: 'Menu lainnya',
            )
          else
            IconButton(
              onPressed:
                  _sedangMenambahUtama ? null : _tambahFilmUtamaKeDaftar,
              icon: _sedangMenambahUtama
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add),
              tooltip: 'Tambah ke Daftar',
            ),
        ],
      ),
        body: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Hero backdrop header bergaya TMDB
              _buildHeaderAlaTmdb(skema, sudahDitonton),
              const SizedBox(height: 16),

              // 2. Baris User Score ala TMDB + tombol Tonton Trailer
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      if (_film.tmdbId > 0) ...[
                        SkorLingkaran(persen: persenSkor, ukuran: 48),
                        const SizedBox(width: 10),
                        Text(
                          labelSkor,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _sedangCariTrailer ? null : _tontonTrailer,
                          icon: _sedangCariTrailer
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.play_arrow),
                          label: Text(
                            _sedangCariTrailer
                                ? 'Mencari...'
                                : 'Tonton Trailer',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 3. Kartu Sinopsis
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sinopsis',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _film.sinopsis.isNotEmpty
                            ? _film.sinopsis
                            : 'Belum ada sinopsis.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: _film.sinopsis.isNotEmpty
                              ? Colors.white70
                              : Colors.white38,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 4. Bagian Pemeran Utama (Cast) dari TMDB (tersembunyi rapi jika offline/kosong)
              if (_sedangMuatTmdb) ...[
                const SizedBox(height: 18),
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ] else if (_detailTmdb != null &&
                  _detailTmdb!.pemeran.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildBagianPemeran(_detailTmdb!.pemeran),
              ],

              // 5. Bagian Ulasan Penonton asli dari TMDB (tersembunyi rapi jika offline/kosong)
              if (_detailTmdb != null && _detailTmdb!.ulasan.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildBagianUlasan(_detailTmdb!.ulasan),
              ],

              // 6. Bagian "Jika Anda Menyukai Ini" (bisa diklik untuk membuka detail filmnya)
              if (_detailTmdb != null &&
                  _detailTmdb!.rekomendasi.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildBagianRekomendasi(_detailTmdb!.rekomendasi),
              ],
              const SizedBox(height: 18),

              // 7. Informasi Film, Rating Bintang, serta tombol Ubah & Hapus jika film ada di daftar
              if (_sudahDiDaftar) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Informasi Film',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildBarisInfo('Judul', _film.judul),
                        _buildBarisInfo('Genre', _film.genre),
                        _buildBarisInfo(
                          'Tahun Rilis',
                          _film.tahunRilis.toString(),
                        ),
                        _buildBarisInfo('Status', _film.status),
                        const Divider(color: Color(0xFF282834), height: 24),
                        const Text(
                          'Rating Anda',
                          style: TextStyle(color: Colors.white60, fontSize: 14),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            // Rating bintang langsung interaktif tanpa perlu membuka tombol Ubah
                            RatingBintang(
                              rating: _film.rating,
                              ukuran: 28,
                              onChanged: (nilaiBaru) {
                                setState(() {
                                  _perbaruiFilmUtamaDiDaftar(
                                    _film.copyWith(rating: nilaiBaru),
                                  );
                                });
                              },
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                teksRating,
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // Atribusi resmi penggunaan TMDB API
              const Text(
                'This product uses the TMDB API but is not endorsed or certified by TMDB.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.white38),
              ),
            ],
          ),
        ),
      );
  }
}
