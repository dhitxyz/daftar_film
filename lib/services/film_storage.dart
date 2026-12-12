import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/film.dart';

// Layanan penyimpanan daftar film secara lokal memakai SharedPreferences
class FilmStorage {
  // Kunci penyimpanan di SharedPreferences
  static const String _storageKey = 'daftar_film_data';

  // Memuat daftar film dari SharedPreferences
  Future<List<Film>> loadFilms() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_storageKey);

    // Tangani kondisi data belum ada atau kosong
    if (jsonString == null || jsonString.isEmpty) {
      return [];
    }

    try {
      final List<dynamic> decoded = jsonDecode(jsonString) as List<dynamic>;
      return decoded
          .map((item) => Film.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // Jika data JSON tidak valid, kembalikan daftar kosong agar tidak crash
      return [];
    }
  }

  // Menyimpan daftar film ke SharedPreferences dalam bentuk JSON string
  Future<void> saveFilms(List<Film> films) async {
    final prefs = await SharedPreferences.getInstance();
    final List<Map<String, dynamic>> jsonList =
        films.map((film) => film.toJson()).toList();
    final String jsonString = jsonEncode(jsonList);

    await prefs.setString(_storageKey, jsonString);
  }
}
