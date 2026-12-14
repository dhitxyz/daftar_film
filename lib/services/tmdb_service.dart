import 'dart:convert';
import 'package:http/http.dart' as http;

// Satu hasil film dari pencarian, katalog, filmografi, atau rekomendasi resmi TMDB
class HasilCariTmdb {
  final int tmdbId;
  final String judul;
  final String genre;
  final int? tahunRilis;
  final String posterUrl;
  final String backdropUrl;
  final String sinopsis;
  final double ratingTmdb;

  const HasilCariTmdb({
    required this.tmdbId,
    required this.judul,
    required this.genre,
    required this.tahunRilis,
    required this.posterUrl,
    this.backdropUrl = '',
    required this.sinopsis,
    this.ratingTmdb = 0,
  });
}

// Data pemeran utama (Cast) dari TMDB
class PemeranTmdb {
  final int personId;
  final String nama;
  final String karakter;
  final String fotoUrl;

  const PemeranTmdb({
    required this.personId,
    required this.nama,
    required this.karakter,
    required this.fotoUrl,
  });
}

// Data profil dan filmografi seorang aktor dari TMDB
class DetailAktorTmdb {
  final int personId;
  final String nama;
  final String fotoUrl;
  final String biografi;
  final String tanggalLahir;
  final String tempatLahir;
  final List<HasilCariTmdb> filmografi;

  const DetailAktorTmdb({
    required this.personId,
    required this.nama,
    required this.fotoUrl,
    required this.biografi,
    required this.tanggalLahir,
    required this.tempatLahir,
    required this.filmografi,
  });
}

// Data ulasan penonton asli dari TMDB
class UlasanTmdb {
  final String penulis;
  final String isi;
  final double? rating;
  final String tanggal;

  const UlasanTmdb({
    required this.penulis,
    required this.isi,
    required this.rating,
    required this.tanggal,
  });
}

// Data tambahan bergaya TMDB untuk halaman detail (backdrop, skor, durasi, cast, ulasan, rekomendasi)
class DetailTambahanTmdb {
  final int tmdbId;
  final String backdropUrl;
  final double ratingTmdb;
  final int durasiMenit;
  final List<PemeranTmdb> pemeran;
  final List<UlasanTmdb> ulasan;
  final List<HasilCariTmdb> rekomendasi;

  const DetailTambahanTmdb({
    required this.tmdbId,
    required this.backdropUrl,
    required this.ratingTmdb,
    required this.durasiMenit,
    required this.pemeran,
    required this.ulasan,
    required this.rekomendasi,
  });
}

// Pembungkus respon pencarian/katalog TMDB lengkap dengan informasi halaman berikutnya
class ResponCariTmdb {
  final List<HasilCariTmdb> hasil;
  final String? pesanError;
  final bool masihAdaHalaman;

  const ResponCariTmdb({
    this.hasil = const [],
    this.pesanError,
    this.masihAdaHalaman = false,
  });
}

// Pembungkus respon pencarian trailer resmi TMDB
class ResponTrailerTmdb {
  final String? trailerKey;
  final String? pesanError;

  const ResponTrailerTmdb({
    this.trailerKey,
    this.pesanError,
  });
}

// Pembungkus respon daftar ulasan TMDB dengan dukungan pagination
class ResponUlasanTmdb {
  final List<UlasanTmdb> ulasan;
  final bool masihAdaHalaman;
  final String? pesanError;

  const ResponUlasanTmdb({
    this.ulasan = const [],
    this.masihAdaHalaman = false,
    this.pesanError,
  });
}

// Layanan pencarian film, katalog, detail tambahan, platform resmi, aktor, & trailer resmi TMDB
class TmdbService {
  // API key diambil dari --dart-define=TMDB_API_KEY=... (tidak ditulis langsung di kode)
  static const String _apiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String _posterBaseUrl = 'https://image.tmdb.org/t/p/w500';
  static const String _backdropBaseUrl = 'https://image.tmdb.org/t/p/w780';
  static const String _profilBaseUrl = 'https://image.tmdb.org/t/p/w185';

  // Pemetaan sederhana ID genre TMDB ke nama genre berbahasa Indonesia
  static const Map<int, String> _petaGenre = {
    28: 'Aksi',
    12: 'Petualangan',
    16: 'Animasi',
    35: 'Komedi',
    80: 'Kriminal',
    99: 'Dokumenter',
    18: 'Drama',
    10751: 'Keluarga',
    14: 'Fantasi',
    36: 'Sejarah',
    27: 'Horor',
    10402: 'Musik',
    9648: 'Misteri',
    10749: 'Romantis',
    878: 'Sci-Fi',
    10770: 'Film TV',
    53: 'Thriller',
    10752: 'Perang',
    37: 'Western',
  };

  bool get isApiKeyTersedia => _apiKey.isNotEmpty;

  // Mengubah list JSON mentah TMDB menjadi List<HasilCariTmdb> (hanya film yang punya poster)
  List<HasilCariTmdb> _parseDaftarFilm(List<dynamic> results, {int batas = 20}) {
    final List<HasilCariTmdb> daftar = [];

    for (final item in results.whereType<Map<String, dynamic>>()) {
      final String posterPath = ((item['poster_path'] as String?) ?? '').trim();
      // Lewati film TMDB yang tidak memiliki poster agar tampilan katalog selalu rapi
      if (posterPath.isEmpty) continue;

      final int tmdbId = (item['id'] as num?)?.toInt() ?? 0;
      final String judul = (item['title'] as String?) ??
          (item['original_title'] as String?) ??
          '';
      if (judul.trim().isEmpty) continue;

      final String tanggalRilis = (item['release_date'] as String?) ?? '';
      final int? tahun = tanggalRilis.length >= 4
          ? int.tryParse(tanggalRilis.substring(0, 4))
          : null;

      final List<dynamic> genreIds =
          (item['genre_ids'] as List<dynamic>?) ?? [];
      final List<String> namaGenre = genreIds
          .map((id) => _petaGenre[(id as num).toInt()])
          .whereType<String>()
          .take(2)
          .toList();

      final String backdropPath = (item['backdrop_path'] as String?) ?? '';
      // Abaikan skor TMDB jika jumlah pemilih terlalu sedikit (< 10) agar tidak muncul 100% semu
      final int jumlahSuara = (item['vote_count'] as num?)?.toInt() ?? 0;
      final double ratingTmdb = jumlahSuara >= 10
          ? ((item['vote_average'] as num?)?.toDouble() ?? 0)
          : 0;

      daftar.add(
        HasilCariTmdb(
          tmdbId: tmdbId,
          judul: judul,
          genre: namaGenre.isNotEmpty ? namaGenre.join(', ') : 'Umum',
          tahunRilis: tahun,
          posterUrl: '$_posterBaseUrl$posterPath',
          backdropUrl:
              backdropPath.isNotEmpty ? '$_backdropBaseUrl$backdropPath' : '',
          sinopsis: ((item['overview'] as String?) ?? '').trim(),
          ratingTmdb: ratingTmdb,
        ),
      );

      if (daftar.length >= batas) break;
    }

    return daftar;
  }

  // Helper umum untuk memanggil endpoint daftar film TMDB dengan dukungan halaman (pagination)
  Future<ResponCariTmdb> _muatDaftarDariEndpoint({
    required String path,
    required Map<String, String> queryParams,
    required int halaman,
    required String pesanKosong,
  }) async {
    if (!isApiKeyTersedia) {
      return const ResponCariTmdb(
        pesanError:
            'API key TMDB belum diatur. Jalankan aplikasi dengan '
            '--dart-define=TMDB_API_KEY=API_KEY_ANDA, atau gunakan form manual.',
      );
    }

    final Uri url = Uri.https('api.themoviedb.org', path, {
      'api_key': _apiKey,
      'page': halaman.toString(),
      ...queryParams,
    });

    try {
      final http.Response respon = await http
          .get(url)
          .timeout(const Duration(seconds: 8));

      if (respon.statusCode == 401) {
        return const ResponCariTmdb(
          pesanError:
              'API key TMDB tidak valid. Periksa nilai --dart-define=TMDB_API_KEY.',
        );
      }

      if (respon.statusCode != 200) {
        return const ResponCariTmdb(
          pesanError: 'Gagal mengambil data dari TMDB. Coba beberapa saat lagi.',
        );
      }

      final Map<String, dynamic> body =
          jsonDecode(respon.body) as Map<String, dynamic>;
      final List<dynamic> results = (body['results'] as List<dynamic>?) ?? [];
      final int totalHalaman = (body['total_pages'] as num?)?.toInt() ?? 1;
      final List<HasilCariTmdb> daftarHasil =
          _parseDaftarFilm(results, batas: 20);

      if (daftarHasil.isEmpty) {
        return ResponCariTmdb(pesanError: pesanKosong);
      }

      return ResponCariTmdb(
        hasil: daftarHasil,
        masihAdaHalaman: halaman < totalHalaman,
      );
    } catch (_) {
      // Fallback aman saat offline, timeout, atau gagal jaringan
      return const ResponCariTmdb(
        pesanError:
            'Tidak bisa terhubung ke TMDB (sedang offline atau koneksi lambat). '
            'Anda tetap bisa memakai fitur daftar film lokal secara offline.',
      );
    }
  }

  // Mencari seluruh film di database TMDB berdasarkan kata kunci judul (mendukung pagination)
  Future<ResponCariTmdb> cariFilm(String kataKunci, {int page = 1}) async {
    final String query = kataKunci.trim();
    if (query.isEmpty) {
      return const ResponCariTmdb(
        pesanError: 'Masukkan judul film terlebih dahulu untuk mencari di TMDB.',
      );
    }

    return _muatDaftarDariEndpoint(
      path: '/3/search/movie',
      queryParams: {
        'query': query,
        'language': 'id-ID',
        'include_adult': 'false',
      },
      halaman: page,
      pesanKosong:
          'Film tidak ditemukan di TMDB. Coba kata kunci lain atau isi manual.',
    );
  }

  // Mengambil daftar film populer dari TMDB per halaman
  Future<ResponCariTmdb> ambilFilmPopuler({int page = 1}) {
    return _muatDaftarDariEndpoint(
      path: '/3/movie/popular',
      queryParams: {'language': 'id-ID'},
      halaman: page,
      pesanKosong: 'Belum ada daftar film dari TMDB.',
    );
  }

  // Mengambil daftar film trending mingguan dari TMDB per halaman
  Future<ResponCariTmdb> ambilFilmTrending({int page = 1}) {
    return _muatDaftarDariEndpoint(
      path: '/3/trending/movie/week',
      queryParams: {'language': 'id-ID'},
      halaman: page,
      pesanKosong: 'Belum ada daftar film trending dari TMDB.',
    );
  }

  // Mengambil daftar film rating tertinggi (Top Rated) dari TMDB per halaman
  Future<ResponCariTmdb> ambilFilmTopRated({int page = 1}) {
    return _muatDaftarDariEndpoint(
      path: '/3/movie/top_rated',
      queryParams: {'language': 'id-ID'},
      halaman: page,
      pesanKosong: 'Belum ada daftar film rating tertinggi dari TMDB.',
    );
  }

  // Mengambil daftar film yang sedang tayang di bioskop dari TMDB per halaman
  Future<ResponCariTmdb> ambilFilmSedangTayang({int page = 1}) {
    return _muatDaftarDariEndpoint(
      path: '/3/movie/now_playing',
      queryParams: {'language': 'id-ID'},
      halaman: page,
      pesanKosong: 'Belum ada daftar film sedang tayang dari TMDB.',
    );
  }

  // Mengambil backdrop, durasi, skor TMDB, platform resmi Indonesia, pemeran (Cast), dan film serupa
  Future<DetailTambahanTmdb?> ambilDetailTambahan({
    int tmdbId = 0,
    required String judul,
    int? tahunRilis,
  }) async {
    if (!isApiKeyTersedia) return null;

    int idFilm = tmdbId;

    // Jika film belum punya tmdbId (input manual/data lama), cari ID-nya lewat judul
    if (idFilm <= 0) {
      final Map<String, String> paramsCari = {
        'api_key': _apiKey,
        'query': judul.trim(),
        'include_adult': 'false',
      };
      if (tahunRilis != null && tahunRilis >= 1888) {
        paramsCari['year'] = tahunRilis.toString();
      }

      try {
        final Uri urlCari =
            Uri.https('api.themoviedb.org', '/3/search/movie', paramsCari);
        final http.Response responCari = await http
            .get(urlCari)
            .timeout(const Duration(seconds: 8));
        if (responCari.statusCode != 200) return null;

        final Map<String, dynamic> bodyCari =
            jsonDecode(responCari.body) as Map<String, dynamic>;
        final List<dynamic> results =
            (bodyCari['results'] as List<dynamic>?) ?? [];
        if (results.isEmpty) return null;

        idFilm =
            ((results.first as Map<String, dynamic>)['id'] as num?)?.toInt() ??
                0;
      } catch (_) {
        return null;
      }
    }

    if (idFilm <= 0) return null;

    // Ambil detail + credits + recommendations dan reviews (en-US) secara paralel
    final Uri urlDetail = Uri.https('api.themoviedb.org', '/3/movie/$idFilm', {
      'api_key': _apiKey,
      'language': 'id-ID',
      'append_to_response': 'credits,recommendations',
    });
    final Uri urlUlasan =
        Uri.https('api.themoviedb.org', '/3/movie/$idFilm/reviews', {
          'api_key': _apiKey,
          'language': 'en-US',
          'page': '1',
        });

    try {
      final List<http.Response> hasilParalel = await Future.wait([
        http.get(urlDetail).timeout(const Duration(seconds: 8)),
        http.get(urlUlasan).timeout(const Duration(seconds: 8)),
      ]);

      final http.Response respon = hasilParalel[0];
      final http.Response responUlasan = hasilParalel[1];
      if (respon.statusCode != 200) return null;

      final Map<String, dynamic> data =
          jsonDecode(respon.body) as Map<String, dynamic>;

      final String backdropPath = (data['backdrop_path'] as String?) ?? '';
      final String backdropUrl =
          backdropPath.isNotEmpty ? '$_backdropBaseUrl$backdropPath' : '';
      // Hanya pakai skor TMDB jika pemilih minimal 10 suara agar tidak muncul 100% semu
      final int jumlahSuara = (data['vote_count'] as num?)?.toInt() ?? 0;
      final double ratingTmdb = jumlahSuara >= 10
          ? ((data['vote_average'] as num?)?.toDouble() ?? 0)
          : 0;
      final int durasiMenit = (data['runtime'] as num?)?.toInt() ?? 0;

      // Parsing maksimal 10 pemeran utama
      final Map<String, dynamic> credits =
          (data['credits'] as Map<String, dynamic>?) ?? {};
      final List<dynamic> castMentah =
          (credits['cast'] as List<dynamic>?) ?? [];
      final List<PemeranTmdb> pemeran = castMentah
          .whereType<Map<String, dynamic>>()
          .take(10)
          .map((item) {
            final String profilePath = (item['profile_path'] as String?) ?? '';
            return PemeranTmdb(
              personId: (item['id'] as num?)?.toInt() ?? 0,
              nama: (item['name'] as String?) ?? '',
              karakter: (item['character'] as String?) ?? '',
              fotoUrl:
                  profilePath.isNotEmpty ? '$_profilBaseUrl$profilePath' : '',
            );
          })
          .where((p) => p.nama.isNotEmpty)
          .toList();

      // Parsing pratinjau ulasan penonton (maksimal 3 kartu geser ke kanan di halaman detail)
      final List<UlasanTmdb> ulasan = [];
      if (responUlasan.statusCode == 200) {
        final Map<String, dynamic> bodyUlasan =
            jsonDecode(responUlasan.body) as Map<String, dynamic>;
        final List<dynamic> listUlasan =
            (bodyUlasan['results'] as List<dynamic>?) ?? [];
        ulasan.addAll(_parseDaftarUlasan(listUlasan, batas: 3));
      }

      // Parsing maksimal 10 film serupa (recommendations)
      final Map<String, dynamic> rekMap =
          (data['recommendations'] as Map<String, dynamic>?) ?? {};
      final List<dynamic> rekMentah = (rekMap['results'] as List<dynamic>?) ?? [];
      final List<HasilCariTmdb> rekomendasi =
          _parseDaftarFilm(rekMentah, batas: 10);

      return DetailTambahanTmdb(
        tmdbId: idFilm,
        backdropUrl: backdropUrl,
        ratingTmdb: ratingTmdb,
        durasiMenit: durasiMenit,
        pemeran: pemeran,
        ulasan: ulasan,
        rekomendasi: rekomendasi,
      );
    } catch (_) {
      // Fallback aman saat offline
      return null;
    }
  }

  // Helper untuk mengubah list JSON ulasan TMDB menjadi List<UlasanTmdb>
  List<UlasanTmdb> _parseDaftarUlasan(List<dynamic> results, {int? batas}) {
    final List<UlasanTmdb> daftar = [];
    for (final item in results.whereType<Map<String, dynamic>>()) {
      final String isi = ((item['content'] as String?) ?? '').trim();
      if (isi.isEmpty) continue;

      final Map<String, dynamic> detailPenulis =
          (item['author_details'] as Map<String, dynamic>?) ?? {};
      final String penulis = ((item['author'] as String?) ??
              (detailPenulis['username'] as String?) ??
              'Anonim')
          .trim();
      final double? ratingPenulis =
          (detailPenulis['rating'] as num?)?.toDouble();
      final String dibuatPada = (item['created_at'] as String?) ?? '';
      final String tanggal =
          dibuatPada.length >= 10 ? dibuatPada.substring(0, 10) : '';

      daftar.add(
        UlasanTmdb(
          penulis: penulis.isNotEmpty ? penulis : 'Anonim',
          isi: isi,
          rating: ratingPenulis,
          tanggal: tanggal,
        ),
      );
      if (batas != null && daftar.length >= batas) break;
    }
    return daftar;
  }

  // Mengambil daftar ulasan penonton TMDB per halaman untuk halaman khusus ulasan
  Future<ResponUlasanTmdb> ambilUlasanFilm(int tmdbId, {int page = 1}) async {
    if (!isApiKeyTersedia || tmdbId <= 0) {
      return const ResponUlasanTmdb(
        pesanError: 'Ulasan tidak tersedia saat ini.',
      );
    }

    final Uri url = Uri.https('api.themoviedb.org', '/3/movie/$tmdbId/reviews', {
      'api_key': _apiKey,
      'language': 'en-US',
      'page': page.toString(),
    });

    try {
      final http.Response respon = await http
          .get(url)
          .timeout(const Duration(seconds: 8));

      if (respon.statusCode != 200) {
        return const ResponUlasanTmdb(
          pesanError: 'Gagal memuat ulasan dari TMDB.',
        );
      }

      final Map<String, dynamic> body =
          jsonDecode(respon.body) as Map<String, dynamic>;
      final List<dynamic> results = (body['results'] as List<dynamic>?) ?? [];
      final int totalHalaman = (body['total_pages'] as num?)?.toInt() ?? 1;
      final List<UlasanTmdb> ulasan = _parseDaftarUlasan(results);

      return ResponUlasanTmdb(
        ulasan: ulasan,
        masihAdaHalaman: page < totalHalaman,
      );
    } catch (_) {
      return const ResponUlasanTmdb(
        pesanError:
            'Tidak bisa memuat ulasan (sedang offline atau koneksi lambat).',
      );
    }
  }

  // Mengambil profil aktor dan daftar film yang pernah dibintanginya dari TMDB
  Future<DetailAktorTmdb?> ambilDetailAktor(int personId) async {
    if (!isApiKeyTersedia || personId <= 0) return null;

    final Uri url = Uri.https('api.themoviedb.org', '/3/person/$personId', {
      'api_key': _apiKey,
      'language': 'en-US',
      'append_to_response': 'movie_credits',
    });

    try {
      final http.Response respon = await http
          .get(url)
          .timeout(const Duration(seconds: 8));
      if (respon.statusCode != 200) return null;

      final Map<String, dynamic> data =
          jsonDecode(respon.body) as Map<String, dynamic>;

      final String profilePath = (data['profile_path'] as String?) ?? '';
      final Map<String, dynamic> credits =
          (data['movie_credits'] as Map<String, dynamic>?) ?? {};
      final List<Map<String, dynamic>> castMentah =
          ((credits['cast'] as List<dynamic>?) ?? [])
              .whereType<Map<String, dynamic>>()
              .toList();

      // Urutkan filmografi berdasarkan popularitas tertinggi dan hilangkan duplikat
      castMentah.sort((a, b) {
        final double popA = (a['popularity'] as num?)?.toDouble() ?? 0;
        final double popB = (b['popularity'] as num?)?.toDouble() ?? 0;
        return popB.compareTo(popA);
      });

      final Set<int> idSudahAda = {};
      final List<Map<String, dynamic>> castUnik = [];
      for (final item in castMentah) {
        final int id = (item['id'] as num?)?.toInt() ?? 0;
        if (id > 0 && !idSudahAda.contains(id)) {
          idSudahAda.add(id);
          castUnik.add(item);
        }
      }

      return DetailAktorTmdb(
        personId: personId,
        nama: (data['name'] as String?) ?? '',
        fotoUrl: profilePath.isNotEmpty ? '$_profilBaseUrl$profilePath' : '',
        biografi: ((data['biography'] as String?) ?? '').trim(),
        tanggalLahir: (data['birthday'] as String?) ?? '',
        tempatLahir: (data['place_of_birth'] as String?) ?? '',
        filmografi: _parseDaftarFilm(castUnik, batas: 20),
      );
    } catch (_) {
      return null;
    }
  }

  // Mengambil ID video trailer YouTube resmi berdasarkan ID film TMDB
  Future<String?> ambilTrailerKey(int tmdbId) async {
    if (!isApiKeyTersedia || tmdbId <= 0) return null;

    // Coba bahasa Indonesia dulu, lalu fallback ke bahasa Inggris
    final String? keyId = await _ambilKeyVideoBerdasarkanBahasa(tmdbId, 'id-ID');
    if (keyId != null && keyId.isNotEmpty) return keyId;

    return _ambilKeyVideoBerdasarkanBahasa(tmdbId, 'en-US');
  }

  Future<String?> _ambilKeyVideoBerdasarkanBahasa(
    int tmdbId,
    String bahasa,
  ) async {
    final Uri url = Uri.https('api.themoviedb.org', '/3/movie/$tmdbId/videos', {
      'api_key': _apiKey,
      'language': bahasa,
    });

    try {
      final http.Response respon = await http
          .get(url)
          .timeout(const Duration(seconds: 8));

      if (respon.statusCode != 200) return null;

      final Map<String, dynamic> body =
          jsonDecode(respon.body) as Map<String, dynamic>;
      final List<dynamic> results = (body['results'] as List<dynamic>?) ?? [];

      // Saring khusus video YouTube
      final List<Map<String, dynamic>> videoYoutube = results
          .whereType<Map<String, dynamic>>()
          .where((item) => item['site'] == 'YouTube' && item['key'] is String)
          .toList();

      if (videoYoutube.isEmpty) return null;

      // Prioritaskan tipe Trailer, lalu Teaser, lalu video YouTube pertama
      for (final item in videoYoutube) {
        if (item['type'] == 'Trailer') {
          return item['key'] as String;
        }
      }
      for (final item in videoYoutube) {
        if (item['type'] == 'Teaser') {
          return item['key'] as String;
        }
      }
      return videoYoutube.first['key'] as String;
    } catch (_) {
      return null;
    }
  }

  // Mencari trailer otomatis berdasarkan judul (berguna untuk film input manual/data lama)
  Future<ResponTrailerTmdb> cariTrailerBerdasarkanJudul(
    String judul, {
    int? tahunRilis,
  }) async {
    if (!isApiKeyTersedia) {
      return const ResponTrailerTmdb(
        pesanError:
            'API key TMDB belum diatur. Jalankan aplikasi dengan '
            '--dart-define=TMDB_API_KEY=API_KEY_ANDA.',
      );
    }

    final Map<String, String> params = {
      'api_key': _apiKey,
      'query': judul.trim(),
      'include_adult': 'false',
    };
    if (tahunRilis != null && tahunRilis >= 1888) {
      params['year'] = tahunRilis.toString();
    }

    final Uri url = Uri.https('api.themoviedb.org', '/3/search/movie', params);

    try {
      final http.Response respon = await http
          .get(url)
          .timeout(const Duration(seconds: 8));

      if (respon.statusCode == 401) {
        return const ResponTrailerTmdb(
          pesanError: 'API key TMDB tidak valid.',
        );
      }
      if (respon.statusCode != 200) {
        return const ResponTrailerTmdb(
          pesanError: 'Gagal mencari trailer di TMDB.',
        );
      }

      final Map<String, dynamic> body =
          jsonDecode(respon.body) as Map<String, dynamic>;
      final List<dynamic> results = (body['results'] as List<dynamic>?) ?? [];

      if (results.isEmpty) {
        return const ResponTrailerTmdb(
          pesanError: 'Trailer resmi tidak ditemukan untuk film ini.',
        );
      }

      final int tmdbId =
          ((results.first as Map<String, dynamic>)['id'] as num?)?.toInt() ?? 0;
      final String? key = await ambilTrailerKey(tmdbId);

      if (key == null || key.isEmpty) {
        return const ResponTrailerTmdb(
          pesanError: 'Trailer YouTube resmi belum tersedia di TMDB.',
        );
      }

      return ResponTrailerTmdb(trailerKey: key);
    } catch (_) {
      return const ResponTrailerTmdb(
        pesanError:
            'Tidak bisa memuat trailer (sedang offline atau koneksi lambat).',
      );
    }
  }
}
