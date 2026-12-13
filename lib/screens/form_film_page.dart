import 'dart:async';
import 'package:flutter/material.dart';
import '../models/film.dart';
import '../services/tmdb_service.dart';
import '../widgets/rating_bintang.dart';
import 'jelajah_tmdb_page.dart';

// Halaman form untuk menambah film baru atau mengubah film yang sudah ada (satu halaman)
class FormFilmPage extends StatefulWidget {
  // Jika null berarti mode tambah, jika berisi Film berarti mode ubah
  final Film? film;
  // Opsional: daftar film tersimpan & callback agar tombol Jelajah TMDB di form tetap sinkron
  final List<Film> daftarFilmAwal;
  final ValueChanged<List<Film>>? onDaftarDiperbarui;

  const FormFilmPage({
    super.key,
    this.film,
    this.daftarFilmAwal = const [],
    this.onDaftarDiperbarui,
  });

  @override
  State<FormFilmPage> createState() => _FormFilmPageState();
}

class _FormFilmPageState extends State<FormFilmPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TmdbService _tmdbService = TmdbService();

  late final TextEditingController _judulController;
  late final TextEditingController _genreController;
  late final TextEditingController _tahunController;
  late final TextEditingController _sinopsisController;

  late String _status;
  late int _rating;
  late String _posterUrl;
  late String _trailerKey;
  late int _tmdbId;
  late String _backdropUrl;
  late List<Film> _daftarFilmTersimpan;

  bool _sedangMencariTmdb = false;
  List<HasilCariTmdb> _hasilTmdb = [];
  Timer? _debounceCari;
  int _urutanPencarian = 0;

  bool get _isModeUbah => widget.film != null;

  @override
  void initState() {
    super.initState();
    final film = widget.film;
    _daftarFilmTersimpan = [...widget.daftarFilmAwal];
    _judulController = TextEditingController(text: film?.judul ?? '');
    _genreController = TextEditingController(text: film?.genre ?? '');
    _tahunController = TextEditingController(
      text: film != null ? film.tahunRilis.toString() : '',
    );
    _sinopsisController = TextEditingController(text: film?.sinopsis ?? '');
    _status = film?.status ?? Film.statusInginDitonton;
    _rating = film?.rating ?? 0;
    _posterUrl = film?.posterUrl ?? '';
    _trailerKey = film?.trailerKey ?? '';
    _tmdbId = film?.tmdbId ?? 0;
    _backdropUrl = film?.backdropUrl ?? '';
  }

  @override
  void dispose() {
    _debounceCari?.cancel();
    _judulController.dispose();
    _genreController.dispose();
    _tahunController.dispose();
    _sinopsisController.dispose();
    super.dispose();
  }

  // Menjalankan pencarian rekomendasi TMDB otomatis saat pengguna mengetik di field Judul Film
  void _onUbahJudul(String nilai) {
    _debounceCari?.cancel();
    final String bersih = nilai.trim();

    if (bersih.length < 2) {
      _urutanPencarian++;
      if (_sedangMencariTmdb || _hasilTmdb.isNotEmpty) {
        setState(() {
          _sedangMencariTmdb = false;
          _hasilTmdb = [];
        });
      }
      return;
    }

    _debounceCari = Timer(const Duration(milliseconds: 350), () {
      _cariDariTmdb(kataKunci: bersih);
    });
  }

  // Mencari rekomendasi film di TMDB secara opsional; jika offline/gagal cukup abaikan agar input manual tetap lancar
  Future<void> _cariDariTmdb({required String kataKunci}) async {
    final String query = kataKunci.trim();
    if (query.length < 2) return;

    final int urutanIni = ++_urutanPencarian;

    setState(() {
      _sedangMencariTmdb = true;
    });

    final ResponCariTmdb respon = await _tmdbService.cariFilm(query);

    // Abaikan respon lama jika pengguna sudah mengetik judul yang lebih baru
    if (!mounted || urutanIni != _urutanPencarian) return;
    setState(() {
      _sedangMencariTmdb = false;
      _hasilTmdb = respon.hasil.take(5).toList();
    });
  }

  // Mengisi otomatis field form sekaligus mengambil trailer resmi dari TMDB
  Future<void> _pilihHasilTmdb(HasilCariTmdb item) async {
    _debounceCari?.cancel();
    _urutanPencarian++;
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _judulController.text = item.judul;
      _genreController.text = item.genre;
      if (item.tahunRilis != null) {
        _tahunController.text = item.tahunRilis.toString();
      }
      _sinopsisController.text = item.sinopsis;
      _posterUrl = item.posterUrl;
      _trailerKey = '';
      _tmdbId = item.tmdbId;
      _backdropUrl = item.backdropUrl;
      _sedangMencariTmdb = false;
      _hasilTmdb = [];
    });

    final String? keyTrailer = await _tmdbService.ambilTrailerKey(item.tmdbId);
    if (!mounted) return;

    setState(() {
      _trailerKey = keyTrailer ?? '';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _trailerKey.isNotEmpty
              ? 'Data & trailer "${item.judul}" diisi otomatis dari TMDB.'
              : 'Data "${item.judul}" diisi dari TMDB.',
        ),
      ),
    );
  }

  // Membuka halaman Jelajah Film TMDB langsung dari dalam halaman Tambah Film
  Future<void> _bukaJelajahTmdb() async {
    final List<Film>? daftarTerbaru = await Navigator.push<List<Film>>(
      context,
      MaterialPageRoute(
        builder: (context) => JelajahTmdbPage(
          daftarFilmAwal: _daftarFilmTersimpan,
        ),
      ),
    );

    if (daftarTerbaru == null || !mounted) return;

    setState(() {
      _daftarFilmTersimpan = daftarTerbaru;
    });
    widget.onDaftarDiperbarui?.call(daftarTerbaru);
  }

  // Memvalidasi form (dan konfirmasi saat mode ubah) lalu mengembalikan objek Film
  Future<void> _simpanFilm() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_isModeUbah) {
      final bool? setuju = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Simpan Perubahan'),
            content: Text(
              'Yakin ingin menyimpan perubahan pada "${_judulController.text.trim()}"?',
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
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      );

      if (setuju != true || !mounted) return;
    }

    final Film hasilFilm = Film(
      id: widget.film?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      judul: _judulController.text.trim(),
      genre: _genreController.text.trim(),
      tahunRilis: int.parse(_tahunController.text.trim()),
      status: _status,
      rating: _rating,
      posterUrl: _posterUrl,
      sinopsis: _sinopsisController.text.trim(),
      trailerKey: _trailerKey,
      tmdbId: _tmdbId,
      backdropUrl: _backdropUrl,
    );

    Navigator.pop(context, hasilFilm);
  }

  // Kartu daftar rekomendasi TMDB yang muncul tepat di bawah field Judul Film
  Widget _buildDaftarRekomendasiTmdb() {
    if (_hasilTmdb.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Rekomendasi TMDB',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white60,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    setState(() {
                      _hasilTmdb = [];
                    });
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close,
                      size: 16,
                      color: Colors.white54,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Divider(color: Color(0xFF282834), height: 1),
            for (final HasilCariTmdb item in _hasilTmdb)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: item.posterUrl.isNotEmpty
                      ? Image.network(
                          item.posterUrl,
                          width: 38,
                          height: 54,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return _buildPosterFallbackKecil();
                          },
                        )
                      : _buildPosterFallbackKecil(),
                ),
                title: Text(
                  item.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${item.genre}${item.tahunRilis != null ? ' • ${item.tahunRilis}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                trailing: const Icon(Icons.add_circle_outline, size: 20),
                onTap: () => _pilihHasilTmdb(item),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPosterFallbackKecil() {
    return Container(
      width: 38,
      height: 54,
      color: const Color(0xFF23232E),
      child: const Icon(Icons.movie_outlined, size: 18, color: Colors.white54),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int tahunMaksimal = DateTime.now().year + 5;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isModeUbah ? 'Ubah Film' : 'Tambah Film'),
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tombol Jelajah Film TMDB di atas form manual
              if (widget.onDaftarDiperbarui != null) ...[
                OutlinedButton(
                  onPressed: _bukaJelajahTmdb,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: const Text('Jelajah Film TMDB'),
                ),
                const SizedBox(height: 16),
              ],

              // Pratinjau poster jika tersedia dari TMDB
              if (_posterUrl.isNotEmpty) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            _posterUrl,
                            width: 48,
                            height: 68,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                width: 48,
                                height: 68,
                                color: const Color(0xFF23232E),
                                child: const Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.white54,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _trailerKey.isNotEmpty
                                ? 'Poster & trailer resmi TMDB terpasang'
                                : 'Poster resmi TMDB terpasang',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _posterUrl = '';
                            });
                          },
                          child: const Text('Hapus'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Input judul film (wajib diisi) sekaligus memunculkan rekomendasi TMDB otomatis saat mengetik
              TextFormField(
                controller: _judulController,
                decoration: InputDecoration(
                  labelText: 'Judul Film',
                  hintText: 'Ketik judul film...',
                  border: const OutlineInputBorder(),
                  suffixIcon: _sedangMencariTmdb
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                textInputAction: TextInputAction.next,
                onChanged: _onUbahJudul,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Judul film wajib diisi';
                  }
                  return null;
                },
              ),
              _buildDaftarRekomendasiTmdb(),
              const SizedBox(height: 16),

              // Input genre film (wajib diisi)
              TextFormField(
                controller: _genreController,
                decoration: const InputDecoration(
                  labelText: 'Genre',
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Genre wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Input tahun rilis (wajib, angka valid, 1888 sampai tahun sekarang + 5)
              TextFormField(
                controller: _tahunController,
                decoration: InputDecoration(
                  labelText: 'Tahun Rilis',
                  hintText: 'Contoh: ${DateTime.now().year}',
                  border: const OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                validator: (value) {
                  final teks = value?.trim() ?? '';
                  if (teks.isEmpty) {
                    return 'Tahun rilis wajib diisi';
                  }

                  final int? tahun = int.tryParse(teks);
                  if (tahun == null) {
                    return 'Tahun rilis harus berupa angka valid';
                  }

                  if (tahun < 1888 || tahun > tahunMaksimal) {
                    return 'Tahun rilis harus antara 1888 sampai $tahunMaksimal';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Pilihan status tonton
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(
                  labelText: 'Status',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: Film.statusInginDitonton,
                    child: Text(Film.statusInginDitonton),
                  ),
                  DropdownMenuItem(
                    value: Film.statusSudahDitonton,
                    child: Text(Film.statusSudahDitonton),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _status = value;
                  });
                },
              ),
              const SizedBox(height: 16),

              // Input rating interaktif memakai 5 ikon bintang
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Rating',
                  border: OutlineInputBorder(),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    RatingBintang(
                      rating: _rating,
                      onChanged: (nilaiBaru) {
                        setState(() {
                          _rating = nilaiBaru;
                        });
                      },
                    ),
                    Text(
                      _rating == 0 ? 'Belum dinilai' : '$_rating / 5',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Input sinopsis opsional (boleh diisi manual atau otomatis dari TMDB)
              TextFormField(
                controller: _sinopsisController,
                decoration: const InputDecoration(
                  labelText: 'Sinopsis (Opsional)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 24),

              // Tombol simpan data film
              ElevatedButton(
                onPressed: _simpanFilm,
                child: const Text('Simpan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
