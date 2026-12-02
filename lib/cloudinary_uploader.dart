import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Uploads image bytes to Cloudinary (unsigned preset), saves the metadata
/// under users/{uid}/uploads, and returns the secure URL.
/// Keep these values in sync with image_upload_page.dart.
const _cloudName = 'kkwt3qh3';
const _uploadPreset = 'student_image_upload';

Future<String> uploadToCloudinaryAndSave(
  Uint8List bytes,
  String filename,
) async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null || user.isAnonymous) {
    throw Exception('Please log in before uploading.');
  }

  final client = http.Client();

  try {
    final request = http.MultipartRequest(
      'POST',
      Uri.https('api.cloudinary.com', '/v1_1/$_cloudName/image/upload'),
    );
    request.fields['upload_preset'] = _uploadPreset;
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );

    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        'Upload rejected (${response.statusCode}). '
        'Check your Cloud Name, preset, and file restrictions.',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final secureUrl = data['secure_url'];

    if (secureUrl is! String || secureUrl.isEmpty) {
      throw Exception('No image URL was returned.');
    }

    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw Exception('The account changed during upload.');
    }

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('uploads')
          .add({
        'imageUrl': secureUrl,
        'publicId': data['public_id'] as String,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      throw Exception(
        'The image reached Cloudinary, but its record '
        'could not be saved in Firestore.',
      );
    }

    return secureUrl;
  } finally {
    client.close();
  }
}
