// Model data untuk satu item film pada aplikasi Daftar Film Ditonton
class Film {
  // Konstanta nilai status yang diizinkan
  static const String statusInginDitonton = 'Ingin Ditonton';
  static const String statusSudahDitonton = 'Sudah Ditonton';

  final String id;
  final String judul;
  final String genre;
  final int tahunRilis;
  final String status; // 'Ingin Ditonton' atau 'Sudah Ditonton'
  final int rating; // 0 sampai 5 (0 berarti belum diberi rating)
  final String posterUrl; // Opsional: URL poster resmi dari TMDB
  final String sinopsis; // Opsional: sinopsis film
  final String trailerKey; // Opsional: ID video trailer YouTube resmi dari TMDB
  final int tmdbId; // Opsional: ID film di TMDB untuk memuat detail tambahan
  final String backdropUrl; // Opsional: URL gambar backdrop lebar dari TMDB

  const Film({
    required this.id,
    required this.judul,
    required this.genre,
    required this.tahunRilis,
    this.status = statusInginDitonton,
    this.rating = 0,
    this.posterUrl = '',
    this.sinopsis = '',
    this.trailerKey = '',
    this.tmdbId = 0,
    this.backdropUrl = '',
  });

  // Mengubah objek Film menjadi Map agar bisa disimpan sebagai JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'judul': judul,
      'genre': genre,
      'tahunRilis': tahunRilis,
      'status': status,
      'rating': rating,
      'posterUrl': posterUrl,
      'sinopsis': sinopsis,
      'trailerKey': trailerKey,
      'tmdbId': tmdbId,
      'backdropUrl': backdropUrl,
    };
  }

  // Membuat objek Film dari Map JSON dengan nilai default aman untuk data lama
  factory Film.fromJson(Map<String, dynamic> json) {
    final String statusMentah =
        (json['status'] as String?) ?? statusInginDitonton;
    final String statusValid = statusMentah == statusSudahDitonton
        ? statusSudahDitonton
        : statusInginDitonton;

    final int ratingMentah = (json['rating'] as num?)?.toInt() ?? 0;
    final int ratingValid = ratingMentah.clamp(0, 5);

    final dynamic tahunMentah = json['tahunRilis'];
    final int tahunValid = tahunMentah is num
        ? tahunMentah.toInt()
        : int.tryParse('${tahunMentah ?? ''}') ?? 0;

    return Film(
      id: (json['id'] as String?) ?? '',
      judul: (json['judul'] as String?) ?? '',
      genre: (json['genre'] as String?) ?? '',
      tahunRilis: tahunValid,
      status: statusValid,
      rating: ratingValid,
      posterUrl: (json['posterUrl'] as String?) ?? '',
      sinopsis: (json['sinopsis'] as String?) ?? '',
      trailerKey: (json['trailerKey'] as String?) ?? '',
      tmdbId: (json['tmdbId'] as num?)?.toInt() ?? 0,
      backdropUrl: (json['backdropUrl'] as String?) ?? '',
    );
  }

  // Membuat salinan objek Film dengan sebagian field yang diperbarui
  Film copyWith({
    String? id,
    String? judul,
    String? genre,
    int? tahunRilis,
    String? status,
    int? rating,
    String? posterUrl,
    String? sinopsis,
    String? trailerKey,
    int? tmdbId,
    String? backdropUrl,
  }) {
    return Film(
      id: id ?? this.id,
      judul: judul ?? this.judul,
      genre: genre ?? this.genre,
      tahunRilis: tahunRilis ?? this.tahunRilis,
      status: status ?? this.status,
      rating: rating ?? this.rating,
      posterUrl: posterUrl ?? this.posterUrl,
      sinopsis: sinopsis ?? this.sinopsis,
      trailerKey: trailerKey ?? this.trailerKey,
      tmdbId: tmdbId ?? this.tmdbId,
      backdropUrl: backdropUrl ?? this.backdropUrl,
    );
  }
}
