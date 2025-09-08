import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:math';
import 'dart:convert';
import 'package:speedapp/screens/login_screen.dart';

import 'package:http/http.dart' as http;

// ---------------- Google Directions API ----------------
const String kGoogleApiKey = "AIzaSyCur1CxttNaxzNXThPT6VlaaSYIPtNxPN8";

Future<List<LatLng>> getDirections(LatLng origin, LatLng destination) async {
  final String url =
      "https://maps.googleapis.com/maps/api/directions/json?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&key=$kGoogleApiKey";

  final response = await http.get(Uri.parse(url));

  if (response.statusCode == 200) {
    final data = json.decode(response.body);
    if (data['routes'] == null || (data['routes'] as List).isEmpty) return [];
    final points = data['routes'][0]['overview_polyline']['points'];
    return decodePolyline(points);
  } else {
    throw Exception("Failed to fetch directions");
  }
}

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

// ---------------- MAIN ----------------
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(DriverApp());
}

class DriverApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Driver Home',
      home: DriverHomeScreen(),
    );
  }
}

class DriverHomeScreen extends StatefulWidget {
  @override
  _DriverHomeScreenState createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  GoogleMapController? mapController;
  LatLng driverPosition = LatLng(24.8607, 67.0011);
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  Map<String, dynamic>? activeRide;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    setState(() {
      driverPosition = LatLng(position.latitude, position.longitude);
      _markers.add(
        Marker(
          markerId: MarkerId("driver"),
          position: driverPosition,
          infoWindow: InfoWindow(title: "Your Location"),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        ),
      );
      mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(driverPosition, 14),
      );
    });
  }

  double _calculateDistance(LatLng start, LatLng end) {
    double distanceInMeters = Geolocator.distanceBetween(
      start.latitude,
      start.longitude,
      end.latitude,
      end.longitude,
    );
    return distanceInMeters / 1000;
  }

  Future<void> acceptRide(DocumentSnapshot ride) async {
    final driverId = FirebaseAuth.instance.currentUser?.uid;
    if (driverId == null) return;

    // 🔹 Fetch ride data
    final rideData = ride.data() as Map<String, dynamic>;

    // 🔹 Get driver wallet
    final driverDoc = await FirebaseFirestore.instance
        .collection('drivers')
        .doc(driverId)
        .get();
    final driverData = driverDoc.data() as Map<String, dynamic>;
    double walletBalance = driverData['wallet']?.toDouble() ?? 0;

    // 🔹 Check minimum wallet balance
    if (walletBalance < 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Wallet balance less than Rs 500. Cannot accept ride."),
        ),
      );
      return;
    }

    // 🔹 Deduct 25% commission
    double commission = rideData['fare'] != null ? rideData['fare'] * 0.20 : 0;

    double newWallet = walletBalance - commission;

    // 🔹 Update driver wallet in Firestore
    await FirebaseFirestore.instance.collection('drivers').doc(driverId).update(
      {'wallet': newWallet},
    );

    // 🔹 Record commission in wallet_transactions
    await FirebaseFirestore.instance.collection('wallet_transactions').add({
      'driverId': driverId,
      'type': 'commission',
      'amount': commission,
      'timestamp': FieldValue.serverTimestamp(),
    });

    // 🔹 Accept ride
    await FirebaseFirestore.instance.collection('rides').doc(ride.id).update({
      'status': 'accepted',
      'driverId': driverId,
    });

    // 🔹 Map & markers setup
    LatLng pickupLatLng = LatLng(
      rideData['pickupLat'] ?? driverPosition.latitude,
      rideData['pickupLng'] ?? driverPosition.longitude,
    );
    LatLng dropLatLng = LatLng(
      rideData['dropLat'] ?? driverPosition.latitude,
      rideData['dropLng'] ?? driverPosition.longitude,
    );

    double distanceInKm = _calculateDistance(pickupLatLng, dropLatLng);
    List<LatLng> routePoints = await getDirections(pickupLatLng, dropLatLng);

    setState(() {
      activeRide = rideData;
      _markers.add(
        Marker(
          markerId: MarkerId('pickup'),
          position: pickupLatLng,
          infoWindow: InfoWindow(title: "Pickup: ${rideData['pickup']}"),
        ),
      );
      _markers.add(
        Marker(
          markerId: MarkerId('drop'),
          position: dropLatLng,
          infoWindow: InfoWindow(title: "Drop: ${rideData['drop']}"),
        ),
      );
      _polylines.clear();
      if (routePoints.isNotEmpty) {
        _polylines.add(
          Polyline(
            polylineId: PolylineId('route'),
            points: routePoints,
            color: Colors.blue,
            width: 5,
          ),
        );
      }
    });

    LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(
        min(pickupLatLng.latitude, dropLatLng.latitude),
        min(pickupLatLng.longitude, dropLatLng.longitude),
      ),
      northeast: LatLng(
        max(pickupLatLng.latitude, dropLatLng.latitude),
        max(pickupLatLng.longitude, dropLatLng.longitude),
      ),
    );

    mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 100));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Ride accepted! Rs ${commission.toStringAsFixed(0)} commission deducted. Distance: ${distanceInKm.toStringAsFixed(2)} km.",
        ),
      ),
    );
  }

  Future<void> cancelRide(DocumentSnapshot ride) async {
    String? selectedReason;
    List<String> reasons = [
      "Customer not reachable",
      "Change of plans",
      "Vehicle issue",
      "Other",
    ];

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Cancel Ride"),
        content: StatefulBuilder(
          builder: (context, setStateDialog) => Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons.map((reason) {
              return RadioListTile<String>(
                title: Text(reason),
                value: reason,
                groupValue: selectedReason,
                onChanged: (value) {
                  setStateDialog(() {
                    selectedReason = value;
                  });
                },
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Close"),
          ),
          ElevatedButton(
            onPressed: () async {
              if (selectedReason != null) {
                await FirebaseFirestore.instance
                    .collection('rides')
                    .doc(ride.id)
                    .update({
                      'status': 'cancelled',
                      'cancelReason': selectedReason,
                      'cancelledBy': 'driver',
                    });

                final customerId = ride['customerId'];
                if (customerId != null) {
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(customerId)
                      .update({
                        'rideCancelledByDriver': true,
                        'cancelReason': selectedReason,
                      });
                }

                setState(() {
                  activeRide = null;
                });

                Navigator.pop(context);

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Ride cancelled. Reason sent to customer."),
                  ),
                );
              }
            },
            child: Text("Cancel Ride"),
          ),
        ],
      ),
    );
  }

  void callCustomer(String number) async {
    final Uri url = Uri(scheme: 'tel', path: number);
    if (await canLaunchUrl(url)) await launchUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Driver Home"),
        backgroundColor: Color(0xFFFF1010),
        titleTextStyle: TextStyle(
          color: Colors.white, // 🔹 Title text white
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.person),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => DriverProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: driverPosition,
              zoom: 14,
            ),
            myLocationEnabled: true,
            markers: _markers,
            polylines: _polylines,
            onMapCreated: (controller) => mapController = controller,
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              height: MediaQuery.of(context).size.height * 0.25,
              color: Colors.white70,
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('rides')
                    .where('status', isEqualTo: 'pending')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData)
                    return Center(child: CircularProgressIndicator());

                  final rides = snapshot.data!.docs;
                  return ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: rides.length,
                    itemBuilder: (context, index) {
                      final ride = rides[index];
                      return Container(
                        width: 250,
                        margin: EdgeInsets.all(8),
                        child: Card(
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("Pickup: ${ride['pickup']}"),
                                Text("Drop: ${ride['drop']}"),
                                ElevatedButton(
                                  onPressed: () => acceptRide(ride),
                                  child: Text("Accept Ride"),
                                ),
                                ElevatedButton(
                                  onPressed: () => cancelRide(ride),
                                  child: Text("Cancel Ride"),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          if (activeRide != null)
            Positioned(
              top: 20,
              right: 20,
              child: Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(blurRadius: 4, color: Colors.black26)],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Customer: ${activeRide!['customerName'] ?? 'N/A'}",
                        ),
                        Text("Pickup: ${activeRide!['pickup']}"),
                        Text("Drop: ${activeRide!['drop']}"),
                      ],
                    ),
                    SizedBox(width: 10),
                    IconButton(
                      icon: Icon(Icons.call, color: Colors.green),
                      onPressed: () =>
                          callCustomer(activeRide!['customerPhone'] ?? ""),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ----------- Driver Profile Screen -------------
class DriverProfileScreen extends StatefulWidget {
  @override
  _DriverProfileScreenState createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  final user = FirebaseAuth.instance.currentUser;
  Map<String, dynamic>? driverData;
  Stream<DocumentSnapshot>? walletStream;

  @override
  void initState() {
    super.initState();
    if (user != null) {
      walletStream = FirebaseFirestore.instance
          .collection('drivers')
          .doc(user!.uid)
          .snapshots();
    }
  }

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => LoginScreen(),
      ), // apka login screen ka widget
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Profile", style: TextStyle(color: Colors.white)),
        iconTheme: IconThemeData(color: Colors.white), // 🔹 Icon white
        backgroundColor: Color(0xFFFF1010),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: walletStream,
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return Center(child: CircularProgressIndicator());

          driverData = snapshot.data!.data() as Map<String, dynamic>?;

          if (driverData == null)
            return Center(child: Text("No profile data found"));

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Name: ${driverData!['fullName'] ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
                ),
                SizedBox(height: 10),
                Text(
                  "Email: ${user?.email ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
                ),
                SizedBox(height: 10),
                Text(
                  "Phone: ${driverData!['phone'] ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
                ),
                SizedBox(height: 20),
                // 🔹 View Wallet Button
                ElevatedButton.icon(
                  onPressed: () {
                    final walletBalance = driverData!['wallet'] ?? 0.0;
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: Text("Wallet Balance"),
                        content: Text("Rs $walletBalance"),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              "Close",
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: Icon(Icons.account_balance_wallet),
                  label: Text(
                    "View Wallet",
                    style: TextStyle(color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFFFF1010),
                  ),
                ),
                SizedBox(height: 30),
                Center(
                  child: ElevatedButton(
                    onPressed: () => logout(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Color(0xFFFF1010),
                    ),
                    child: Text("Logout"),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
