import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_place/google_place.dart';
import 'package:permission_handler/permission_handler.dart';
import 'signup_screen.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

// Replace with your Google API Key
const String kGoogleApiKey = "AIzaSyCur1CxttNaxzNXThPT6VlaaSYIPtNxPN8";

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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(MyApp());
}

Future<void> requestLocationPermission() async {
  if (await Permission.location.request().isGranted) {
    print("Location permission granted");
  } else {
    print("Location permission denied");
  }
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Customer Home',
      home: CustomerHomeScreen(),
    );
  }
}

class CustomerHomeScreen extends StatefulWidget {
  @override
  _CustomerHomeScreenState createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  TextEditingController pickupController = TextEditingController();
  TextEditingController dropController = TextEditingController();

  bool rideBooked = false;
  Map<String, String> driverInfo = {};
  GoogleMapController? mapController;
  LatLng initialPosition = LatLng(24.8607, 67.0011);

  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  final Map<String, double> baseFare = {'Car': 300, 'Bike': 150, 'Auto': 200};

  LatLng? pickupLatLng;
  LatLng? dropLatLng;

  String? selectedRide;

  @override
  void initState() {
    super.initState();
    requestLocationPermission();
  }

  Future<void> bookRide() async {
    if (pickupController.text.isEmpty || dropController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Please select both pickup and drop locations")),
      );
      return;
    }

    final customerId = FirebaseAuth.instance.currentUser?.uid ?? "guest";

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(customerId)
        .get();
    final customerData = userDoc.data();

    Map<String, double> ridePrices = dynamicPrices();

    final rideRef = await FirebaseFirestore.instance.collection('rides').add({
      'customerId': customerId,
      'customerName': customerData?['fullName'] ?? '',
      'customerPhone': customerData?['phone'] ?? '',
      'pickup': pickupController.text,
      'drop': dropController.text,
      'pickupLat': pickupLatLng?.latitude ?? 0,
      'pickupLng': pickupLatLng?.longitude ?? 0,
      'dropLat': dropLatLng?.latitude ?? 0,
      'dropLng': dropLatLng?.longitude ?? 0,
      'rideType': selectedRide ?? 'Car',
      'status': 'pending',
      'fare': ridePrices,
      'rideTime': FieldValue.serverTimestamp(),
    });

    final driverQuery = await FirebaseFirestore.instance
        .collection('drivers')
        .where('status', isEqualTo: 'available')
        .limit(1)
        .get();

    if (driverQuery.docs.isNotEmpty) {
      final driverDoc = driverQuery.docs.first;
      final driverData = driverDoc.data();
      final driverId = driverDoc.id;

      await rideRef.update({'driverId': driverId, 'status': 'assigned'});
      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(driverId)
          .update({'status': 'busy'});

      setState(() {
        rideBooked = true;
        driverInfo = {
          'name': driverData['fullName'] ?? 'No Name',
          'phone': driverData['phone'] ?? 'No Phone',
          'eta': '10 min',
        };
      });
    } else {
      setState(() {
        rideBooked = false;
        driverInfo = {};
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No drivers available right now')));
    }
  }

  void callNumber(String number) async {
    final Uri url = Uri(scheme: 'tel', path: number);
    if (await canLaunchUrl(url)) await launchUrl(url);
  }

  Future<void> handleLocationSearch(TextEditingController controller) async {
    GooglePlace googlePlace = GooglePlace(kGoogleApiKey);
    List<AutocompletePrediction> predictions = [];

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              contentPadding: EdgeInsets.all(8),
              content: SizedBox(
                height: 400,
                width: double.maxFinite,
                child: Column(
                  children: [
                    TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: controller == pickupController
                            ? "Search Pickup Location"
                            : "Search Drop Location",
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) async {
                        if (value.isEmpty) {
                          setStateDialog(() => predictions = []);
                          return;
                        }
                        var result = await googlePlace.autocomplete.get(
                          value,
                          components: [Component("country", "pk")],
                        );
                        if (result != null && result.predictions != null) {
                          setStateDialog(
                            () => predictions = result.predictions!,
                          );
                        }
                      },
                    ),
                    SizedBox(height: 10),
                    Flexible(
                      child: ListView.builder(
                        itemCount: predictions.length,
                        itemBuilder: (context, index) {
                          return ListTile(
                            leading: Icon(Icons.location_on, color: Colors.red),
                            title: Text(predictions[index].description ?? ""),
                            onTap: () async {
                              final details = await googlePlace.details.get(
                                predictions[index].placeId!,
                              );
                              if (details != null && details.result != null) {
                                controller.text =
                                    details.result!.formattedAddress ?? '';
                                LatLng latLng = LatLng(
                                  details.result!.geometry!.location!.lat!,
                                  details.result!.geometry!.location!.lng!,
                                );
                                setState(() {
                                  if (controller == pickupController) {
                                    pickupLatLng = latLng;
                                  } else {
                                    dropLatLng = latLng;
                                  }
                                  _markers.removeWhere(
                                    (m) => m.markerId.value == controller.text,
                                  );
                                  _markers.add(
                                    Marker(
                                      markerId: MarkerId(controller.text),
                                      position: latLng,
                                      infoWindow: InfoWindow(
                                        title: controller.text,
                                      ),
                                    ),
                                  );
                                });
                                if (pickupLatLng != null &&
                                    dropLatLng != null) {
                                  List<LatLng> routePoints =
                                      await getDirections(
                                        pickupLatLng!,
                                        dropLatLng!,
                                      );
                                  setState(() {
                                    _polylines.clear();
                                    _polylines.add(
                                      Polyline(
                                        polylineId: PolylineId('route'),
                                        points: routePoints,
                                        color: Colors.blue,
                                        width: 5,
                                      ),
                                    );
                                  });
                                }
                                mapController?.animateCamera(
                                  CameraUpdate.newLatLngZoom(latLng, 15),
                                );
                              }
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget rideOptionCard(String type, double price) {
    bool isSelected = selectedRide == type;
    return GestureDetector(
      onTap: () {
        setState(() {
          selectedRide = type;
        });
      },
      child: Container(
        width: 120,
        margin: EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected ? Colors.red : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(blurRadius: 4, color: Colors.black26)],
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  type,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Colors.black,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  "Rs. ${price.toStringAsFixed(0)}",
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.black,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 🔹 Dynamic Prices Calculation
  // 🔹 Dynamic Prices Calculation
  Map<String, double> dynamicPrices() {
    double distanceInKm = 0;
    if (pickupLatLng != null && dropLatLng != null) {
      distanceInKm = calculateDistance(pickupLatLng!, dropLatLng!);
    }

    // ✅ Round distance yahi karna hai
    int roundedKm = distanceInKm.ceil();

    return {
      "Bike": calculateFare(roundedKm.toDouble(), "bike"),
      "Car": calculateFare(roundedKm.toDouble(), "car"),
      "Auto": calculateFare(roundedKm.toDouble(), "rickshaw"),
    };
  }

  // 🔹 Fare Logic
  // 🔹 Fare Logic (Rounded Km ke sath)
  double calculateFare(double distanceInKm, String vehicleType) {
    int roundedKm = distanceInKm.ceil(); // decimal ko upar round kiya
    double fare = 0;

    if (vehicleType == "bike") {
      if (roundedKm <= 1) {
        fare = 70;
      } else {
        fare = 70 + ((roundedKm - 1) * 20);
      }
    } else if (vehicleType == "car") {
      if (roundedKm <= 1) {
        fare = 200;
      } else {
        fare = 200 + ((roundedKm - 1) * 45);
      }
    } else if (vehicleType == "rickshaw") {
      if (roundedKm <= 1) {
        fare = 100;
      } else {
        fare = 100 + ((roundedKm - 1) * 25);
      }
    }

    return fare;
  }

  // 🔹 Distance Calculation Function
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFFF1010),
      appBar: AppBar(
        backgroundColor: Color(0xFFFF1010),
        elevation: 0,
        title: Text('Customer Home', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            icon: Icon(Icons.person, color: Colors.white),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () => handleLocationSearch(pickupController),
                      child: Container(
                        padding: EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.location_on, color: Colors.red),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                pickupController.text.isEmpty
                                    ? "Pickup Location"
                                    : pickupController.text,
                                style: TextStyle(fontSize: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => handleLocationSearch(dropController),
                      child: Container(
                        padding: EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.flag, color: Colors.red),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                dropController.text.isEmpty
                                    ? "Drop Location"
                                    : dropController.text,
                                style: TextStyle(fontSize: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: initialPosition,
                    zoom: 12,
                  ),
                  markers: _markers,
                  polylines: _polylines,
                  myLocationEnabled: true,
                  myLocationButtonEnabled: true,
                  onMapCreated: (controller) => mapController = controller,
                ),
              ),
              Container(
                height: 90,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    rideOptionCard('Car', dynamicPrices()['Car']!),
                    rideOptionCard('Bike', dynamicPrices()['Bike']!),
                    rideOptionCard('Auto', dynamicPrices()['Auto']!),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: bookRide,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Color(0xFFFF1010),
                      padding: EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'BOOK RIDE',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: 20,
            right: 20,
            child: rideBooked
                ? Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(blurRadius: 4, color: Colors.black26),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Driver: ${driverInfo['name']}'),
                                Text('ETA: ${driverInfo['eta']}'),
                              ],
                            ),
                            SizedBox(width: 10),
                            IconButton(
                              icon: Icon(Icons.call, color: Colors.green),
                              onPressed: () {
                                callNumber(driverInfo['phone']!);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white70,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Ride not booked',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ProfileScreen remains same
class ProfileScreen extends StatelessWidget {
  final user = FirebaseAuth.instance.currentUser;

  Future<Map<String, dynamic>?> getUserData() async {
    if (user == null) return null;
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .get();
    return snapshot.data();
  }

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => SignupScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "Profile",
          style: TextStyle(color: Colors.white), // 🔹 Title ko white
        ),
        backgroundColor: Color(0xFFFF1010),
        iconTheme: IconThemeData(color: Colors.white), // 🔹 Icons white
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: getUserData(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData) {
            return Center(child: Text("No profile data found"));
          }

          final data = snapshot.data!;
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Name: ${data['fullName'] ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
                ),
                SizedBox(height: 10),
                Text(
                  "Email: ${user?.email ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
                ),
                SizedBox(height: 10),
                Text(
                  "Phone: ${data['phone'] ?? 'Not set'}",
                  style: TextStyle(fontSize: 18),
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
