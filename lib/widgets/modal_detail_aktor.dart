import 'package:flutter/material.dart';

import '../models/film.dart';
import '../services/tmdb_service.dart';
import '../widgets/skor_lingkaran.dart';

// Modal bottom sheet untuk menampilkan profil & filmografi aktor tanpa berpindah halaman penuh
class ModalDetailAktor extends StatefulWidget {
  final PemeranTmdb pemeran;
  final List<Film> daftarFilm;
  final ValueChanged<List<Film>> onDaftarBerubah;
  final ValueChanged<HasilCariTmdb> onPilihFilm;

  const ModalDetailAktor({
    super.key,
    required this.pemeran,
    required this.daftarFilm,
    required this.onDaftarBerubah,
    required this.onPilihFilm,
  });

  @override
  State<ModalDetailAktor> createState() => _ModalDetailAktorState();
}

class _ModalDetailAktorState extends State<ModalDetailAktor> {
  final TmdbService _tmdbService = TmdbService();

  late List<Film> _daftarFilm;
  bool _sedangMemuat = true;
  DetailAktorTmdb? _detailAktor;
  final Set<int> _sedangMenambahId = {};

  @override
  void initState() {
    super.initState();
    _daftarFilm = [...widget.daftarFilm];
    _muatDetailAktor();
  }

  // Memuat profil & filmografi aktor dari TMDB dengan fallback aman saat offline
  Future<void> _muatDetailAktor() async {
    setState(() {
      _sedangMemuat = true;
    });

    final DetailAktorTmdb? data = await _tmdbService.ambilDetailAktor(
      widget.pemeran.personId,
    );

    if (!mounted) return;
    setState(() {
      _detailAktor = data;
      _sedangMemuat = false;
    });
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

  // Menambahkan film dari filmografi aktor langsung ke daftar "Ingin Ditonton"
  Future<void> _tambahFilm(HasilCariTmdb item) async {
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

    final List<Film> daftarBaru = [..._daftarFilm, filmBaru];
    setState(() {
      _sedangMenambahId.remove(item.tmdbId);
      _daftarFilm = daftarBaru;
    });
    widget.onDaftarBerubah(daftarBaru);
  }

  // Menghapus film dari daftar saat tombol Tersimpan ditekan (dengan AlertDialog konfirmasi)
  Future<void> _hapusFilm(Film filmTersimpan) async {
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

    final List<Film> daftarBaru = _daftarFilm
        .where((f) => f.id != filmTersimpan.id)
        .toList();
    setState(() {
      _daftarFilm = daftarBaru;
    });
    widget.onDaftarBerubah(daftarBaru);
  }

  Widget _buildKartuFilm(HasilCariTmdb item) {
    final Film? filmTersimpan = _cariFilmTersimpan(item);
    final bool sudahTersimpan = filmTersimpan != null;
    final bool sedangMenambah = _sedangMenambahId.contains(item.tmdbId);
    final int skorPersen = (item.ratingTmdb * 10).round();

    final Widget posterFallback = Container(
      width: 52,
      height: 76,
      decoration: BoxDecoration(
        color: const Color(0xFF23232E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.movie_outlined, size: 20, color: Colors.white54),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: const Color(0xFF1D1D26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pop(context);
          widget.onPilihFilm(item);
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                height: 82,
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: item.posterUrl.isNotEmpty
                          ? Image.network(
                              item.posterUrl,
                              width: 52,
                              height: 76,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  posterFallback,
                            )
                          : posterFallback,
                    ),
                    if (skorPersen > 0)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: SkorLingkaran(persen: skorPersen, ukuran: 28),
                      ),
                  ],
                ),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.genre}${item.tahunRilis != null ? ' • ${item.tahunRilis}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Tombol ikon bulat tanpa teks (+ untuk tambah, checklist hijau jika sudah tersimpan)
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
                            _hapusFilm(filmTersimpan);
                          } else {
                            _tambahFilm(item);
                          }
                        },
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Center(
                      child: sedangMenambah
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              sudahTersimpan ? Icons.check : Icons.add,
                              size: 19,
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
    final String fotoUrl = _detailAktor?.fotoUrl.isNotEmpty == true
        ? _detailAktor!.fotoUrl
        : widget.pemeran.fotoUrl;
    final String nama = _detailAktor?.nama.isNotEmpty == true
        ? _detailAktor!.nama
        : widget.pemeran.nama;
    final List<HasilCariTmdb> filmografi = _detailAktor?.filmografi ?? const [];

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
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
              // Pegangan modal di bagian atas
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

              // Isi modal yang bisa di-scroll
              Expanded(
                child: _sedangMemuat
                    ? const Center(child: CircularProgressIndicator())
                    : _detailAktor == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.wifi_off_outlined,
                                size: 36,
                                color: Colors.white54,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Profil aktor gagal dimuat (periksa koneksi internet).',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white70),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: _muatDetailAktor,
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: filmografi.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: fotoUrl.isNotEmpty
                                          ? Image.network(
                                              fotoUrl,
                                              width: 78,
                                              height: 108,
                                              fit: BoxFit.cover,
                                              errorBuilder: (
                                                context,
                                                error,
                                                stackTrace,
                                              ) => _buildFotoFallback(),
                                            )
                                          : _buildFotoFallback(),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            nama,
                                            style: const TextStyle(
                                              fontSize: 19,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          if (widget
                                              .pemeran
                                              .karakter
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Peran: ${widget.pemeran.karakter}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Colors.white70,
                                              ),
                                            ),
                                          ],
                                          if (_detailAktor!
                                              .tanggalLahir
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Lahir: ${_detailAktor!.tanggalLahir}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.white60,
                                              ),
                                            ),
                                          ],
                                          if (_detailAktor!
                                              .tempatLahir
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              _detailAktor!.tempatLahir,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () => Navigator.pop(context),
                                      icon: const Icon(
                                        Icons.close,
                                        color: Colors.white60,
                                      ),
                                      tooltip: 'Tutup',
                                    ),
                                  ],
                                ),
                                if (_detailAktor!.biografi.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _detailAktor!.biografi,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.45,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                const Text(
                                  'Film yang Dibintangi',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            );
                          }
                          return _buildKartuFilm(filmografi[index - 1]);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFotoFallback() {
    return Container(
      width: 78,
      height: 108,
      color: const Color(0xFF23232E),
      child: const Icon(Icons.person_outline, size: 32, color: Colors.white38),
    );
  }
}
