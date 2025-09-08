import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math' show cos, sqrt, asin;
import 'maps_service.dart'; // 🔹 yahan tumhari directions & polyline wali helper file hogi

class CustomerHomeScreen extends StatefulWidget {
  @override
  _CustomerHomeScreenState createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final TextEditingController pickupController = TextEditingController();
  final TextEditingController dropController = TextEditingController();
  String rideType = "Car";
  DocumentSnapshot? assignedDriver;
  String? rideId;

  /// 🔹 Distance calculate karne ke liye helper (Haversine formula)
  double _calculateDistance(lat1, lon1, lat2, lon2) {
    var p = 0.017453292519943295; // pi/180
    var a =
        0.5 -
        cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a)); // 2*R*asin..
  }

  /// 🔹 Ride book function
  Future<void> bookRide() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Please login to book a ride")));
      return;
    }

    if (pickupController.text.isEmpty || dropController.text.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Enter pickup & drop locations")));
      return;
    }

    // ✅ nearest driver find karo
    QuerySnapshot driversSnapshot = await FirebaseFirestore.instance
        .collection('drivers')
        .where('isAvailable', isEqualTo: true)
        .get();

    if (driversSnapshot.docs.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("No drivers available right now")));
      return;
    }

    // For simplicity, customer ki pickup ko ek random lat/lng assign karte hain
    double pickupLat = 30.1500;
    double pickupLng = 72.6500;

    DocumentSnapshot? nearestDriver;
    double minDistance = double.infinity;

    for (var doc in driversSnapshot.docs) {
      double dLat = doc['lat'];
      double dLng = doc['lng'];
      double distance = _calculateDistance(pickupLat, pickupLng, dLat, dLng);
      if (distance < minDistance) {
        minDistance = distance;
        nearestDriver = doc;
      }
    }

    if (nearestDriver == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("No nearby drivers found")));
      return;
    }

    // ✅ ride create karo
    DocumentReference rideRef = await FirebaseFirestore.instance
        .collection('rides')
        .add({
          'customerId': user.uid,
          'pickup': pickupController.text,
          'drop': dropController.text,
          'rideType': rideType,
          'driverId': nearestDriver.id,
          'status': 'booked',
          'createdAt': FieldValue.serverTimestamp(),
        });

    setState(() {
      assignedDriver = nearestDriver;
      rideId = rideRef.id;
    });

    // Driver ko update karo
    await FirebaseFirestore.instance
        .collection('drivers')
        .doc(nearestDriver.id)
        .update({'isAvailable': false});

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text("Driver assigned successfully")));
  }

  /// 🔹 Ride cancel function
  Future<void> cancelRide() async {
    if (rideId != null && assignedDriver != null) {
      await FirebaseFirestore.instance.collection('rides').doc(rideId).update({
        'status': 'cancelled',
      });

      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(assignedDriver!.id)
          .update({'isAvailable': true});

      setState(() {
        rideId = null;
        assignedDriver = null;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Ride cancelled")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "Customer Home",
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Color(0xffFF0101),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 🔹 Pickup field
            TextField(
              controller: pickupController,
              decoration: InputDecoration(
                labelText: "Pickup Location",
                prefixIcon: Icon(Icons.my_location, color: Colors.red),
              ),
            ),
            SizedBox(height: 12),

            // 🔹 Drop field
            TextField(
              controller: dropController,
              decoration: InputDecoration(
                labelText: "Drop Location",
                prefixIcon: Icon(Icons.location_on, color: Colors.red),
              ),
            ),
            SizedBox(height: 12),

            // 🔹 Ride type selector
            SizedBox(
              height: 80,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  rideTypeCard("Car"),
                  rideTypeCard("Bike"),
                  rideTypeCard("Auto"),
                ],
              ),
            ),
            SizedBox(height: 20),

            // 🔹 Book Ride Button
            ElevatedButton(
              onPressed: bookRide,
              style: ElevatedButton.styleFrom(
                backgroundColor: Color(0xffFF0101),
                foregroundColor: Colors.white,
                minimumSize: Size(double.infinity, 50),
              ),
              child: Text("BOOK RIDE", style: TextStyle(fontSize: 18)),
            ),

            SizedBox(height: 20),

            // 🔹 Ride in progress panel
            if (assignedDriver != null)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(),
                    Text(
                      "🚖 Ride in Progress",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 10),

                    // Driver info + live location
                    StreamBuilder<DocumentSnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('drivers')
                          .doc(assignedDriver!.id)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return Center(
                            child: CircularProgressIndicator(
                              color: Color(0xffFF0101),
                            ),
                          );
                        }
                        var driverData = snapshot.data!;
                        return ListTile(
                          leading: Icon(Icons.person, color: Colors.red),
                          title: Text("Driver: ${driverData['name']}"),
                          subtitle: Text(
                            "Vehicle: ${driverData['vehicle']} \nLocation: ${driverData['lat']}, ${driverData['lng']}",
                          ),
                          trailing: IconButton(
                            icon: Icon(Icons.call, color: Colors.green),
                            onPressed: () {
                              // 🔹 Call driver ka function (future me add karna)
                            },
                          ),
                        );
                      },
                    ),

                    SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: cancelRide,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey,
                        foregroundColor: Colors.white,
                        minimumSize: Size(double.infinity, 45),
                      ),
                      child: Text("Cancel Ride"),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // 🔹 Ride type card widget
  Widget rideTypeCard(String type) {
    return GestureDetector(
      onTap: () {
        setState(() {
          rideType = type;
        });
      },
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 8),
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: rideType == type ? Colors.red : Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            type,
            style: TextStyle(
              fontSize: 16,
              color: rideType == type ? Colors.white : Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}
