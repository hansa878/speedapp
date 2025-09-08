import 'dart:convert';
import 'dart:math';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

const String kGoogleApiKey =
    "AIzaSyCur1CxttNaxzNXThPT6VlaaSYIPtNxPN8"; // 🔑 Replace with your key

/// ✅ Get directions (polyline points)
Future<List<LatLng>> getDirections(LatLng origin, LatLng destination) async {
  final String url =
      "https://maps.googleapis.com/maps/api/directions/json?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&key=$kGoogleApiKey";

  final response = await http.get(Uri.parse(url));

  if (response.statusCode == 200) {
    final data = json.decode(response.body);
    if ((data['routes'] as List).isEmpty) return [];
    final points = data['routes'][0]['overview_polyline']['points'];
    return decodePolyline(points);
  } else {
    throw Exception("Failed to fetch directions");
  }
}

/// ✅ Decode polyline
List<LatLng> decodePolyline(String encoded) {
  List<LatLng> poly = [];
  int index = 0, len = encoded.length;
  int lat = 0, lng = 0;

  while (index < len) {
    int b, shift = 0, result = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1F) << shift;
      shift += 5;
    } while (b >= 0x20);
    int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
    lat += dlat;

    shift = 0;
    result = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1F) << shift;
      shift += 5;
    } while (b >= 0x20);
    int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
    lng += dlng;

    poly.add(LatLng(lat / 1E5, lng / 1E5));
  }

  return poly;
}

/// ✅ Calculate distance in KM (Haversine Formula)
double calculateDistance(LatLng start, LatLng end) {
  const double R = 6371; // Radius of Earth in km
  double dLat = _deg2rad(end.latitude - start.latitude);
  double dLon = _deg2rad(end.longitude - start.longitude);
  double a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(_deg2rad(start.latitude)) *
          cos(_deg2rad(end.latitude)) *
          sin(dLon / 2) *
          sin(dLon / 2);
  double c = 2 * atan2(sqrt(a), sqrt(1 - a));
  return R * c;
}

double _deg2rad(double deg) {
  return deg * (pi / 180.0);
}

/// ✅ Get estimated travel time (in minutes)
Future<int> getTravelTime(LatLng origin, LatLng destination) async {
  final String url =
      "https://maps.googleapis.com/maps/api/directions/json?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&key=$kGoogleApiKey";

  final response = await http.get(Uri.parse(url));

  if (response.statusCode == 200) {
    final data = json.decode(response.body);
    if ((data['routes'] as List).isEmpty) return 0;
    final duration =
        data['routes'][0]['legs'][0]['duration']['value']; // seconds
    return (duration / 60).ceil(); // minutes
  } else {
    throw Exception("Failed to fetch travel time");
  }
}
