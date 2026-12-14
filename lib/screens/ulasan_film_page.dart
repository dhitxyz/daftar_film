import 'package:flutter/material.dart';
import '../services/tmdb_service.dart';
import '../widgets/skor_lingkaran.dart';

// Halaman khusus semua ulasan penonton TMDB bergaya Play Store (ringkasan skor, filter, & pagination)
class UlasanFilmPage extends StatefulWidget {
  final int tmdbId;
  final String judulFilm;
  final double ratingTmdb;
  final List<UlasanTmdb> ulasanAwal;

  const UlasanFilmPage({
    super.key,
    required this.tmdbId,
    required this.judulFilm,
    required this.ratingTmdb,
    this.ulasanAwal = const [],
  });

  @override
  State<UlasanFilmPage> createState() => _UlasanFilmPageState();
}

class _UlasanFilmPageState extends State<UlasanFilmPage> {
  final TmdbService _tmdbService = TmdbService();

  List<UlasanTmdb> _daftarUlasan = [];
  final Set<int> _ulasanDiperluas = {};
  int _halamanSaatIni = 1;
  bool _masihAdaHalaman = false;
  bool _sedangMemuat = true;
  bool _sedangMuatBerikutnya = false;
  String? _pesanError;

  @override
  void initState() {
    super.initState();
    _daftarUlasan = [...widget.ulasanAwal];
    _muatUlasan(reset: true);
  }

  // Memuat semua ulasan dari TMDB per halaman dengan fallback aman saat offline
  Future<void> _muatUlasan({required bool reset}) async {
    if (reset) {
      setState(() {
        _sedangMemuat = _daftarUlasan.isEmpty;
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
    final ResponUlasanTmdb respon = await _tmdbService.ambilUlasanFilm(
      widget.tmdbId,
      page: halamanTujuan,
    );

    if (!mounted) return;
    setState(() {
      _sedangMemuat = false;
      _sedangMuatBerikutnya = false;

      if (reset) {
        if (respon.ulasan.isNotEmpty) {
          _daftarUlasan = respon.ulasan;
        }
        _pesanError = respon.pesanError;
      } else if (respon.ulasan.isNotEmpty) {
        _daftarUlasan = [..._daftarUlasan, ...respon.ulasan];
      }

      if (respon.ulasan.isNotEmpty) {
        _halamanSaatIni = halamanTujuan;
        _masihAdaHalaman = respon.masihAdaHalaman;
      } else if (!reset) {
        _masihAdaHalaman = false;
      }
    });
  }

  // Header ringkasan rating ala halaman ulasan Play Store
  Widget _buildHeaderRingkasan() {
    final int skorPersen = (widget.ratingTmdb * 10).round();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SkorLingkaran(persen: skorPersen, ukuran: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.ratingTmdb > 0
                        ? '${widget.ratingTmdb.toStringAsFixed(1)} / 10'
                        : 'Belum ada skor',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_daftarUlasan.length} ulasan penonton TMDB',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white60,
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

  // Kartu satu ulasan lengkap dengan opsi Baca selengkapnya / Tutup
  Widget _buildKartuUlasan(UlasanTmdb ulasan, int index) {
    final bool diperluas = _ulasanDiperluas.contains(index);
    final bool panjang = ulasan.isi.length > 220;
    final String inisial =
        ulasan.penulis.isNotEmpty ? ulasan.penulis[0].toUpperCase() : '?';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: const Color(0xFF282834),
                  child: Text(
                    inisial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ulasan.penulis,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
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
                ),
                if (ulasan.rating != null && ulasan.rating! > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF23232E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 13, color: Colors.amber),
                        const SizedBox(width: 4),
                        Text(
                          '${ulasan.rating!.toStringAsFixed(ulasan.rating! % 1 == 0 ? 0 : 1)}/10',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              ulasan.isi,
              maxLines: diperluas ? null : 5,
              overflow:
                  diperluas ? TextOverflow.visible : TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.white70,
              ),
            ),
            if (panjang) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      if (diperluas) {
                        _ulasanDiperluas.remove(index);
                      } else {
                        _ulasanDiperluas.add(index);
                      }
                    });
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    diperluas ? 'Tutup' : 'Baca selengkapnya',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              widget.judulFilm,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Ulasan Penonton',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
      ),
      body: _sedangMemuat
          ? const Center(child: CircularProgressIndicator())
          : _pesanError != null && _daftarUlasan.isEmpty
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
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () => _muatUlasan(reset: true),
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
                  onRefresh: () => _muatUlasan(reset: true),
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: _daftarUlasan.length + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _buildHeaderRingkasan();
                      }

                      if (index == _daftarUlasan.length + 1) {
                        return Column(
                          children: [
                            if (_masihAdaHalaman) ...[
                              const SizedBox(height: 4),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: _sedangMuatBerikutnya
                                      ? null
                                      : () => _muatUlasan(reset: false),
                                  icon: _sedangMuatBerikutnya
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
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
                              padding: EdgeInsets.only(top: 14, bottom: 8),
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

                      return _buildKartuUlasan(_daftarUlasan[index - 1], index);
                    },
                  ),
                ),
    );
  }
}
