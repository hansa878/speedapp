import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'customer_home.dart';
import 'driver_home.dart';
import 'login_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthWrapper extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // 🔹 Loading state
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xffFF0101)),
            ),
          );
        }

        // 🔹 Agar user logged out hai
        if (!snapshot.hasData || snapshot.data == null) {
          return LoginScreen();
        }

        // 🔹 Agar user login hai → role check karo
        final user = snapshot.data!;
        return FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(
                body: Center(
                  child: CircularProgressIndicator(color: Color(0xffFF0101)),
                ),
              );
            }

            if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
              // 🔹 Driver check karo agar users collection me record na mile
              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('drivers')
                    .doc(user.uid)
                    .get(),
                builder: (context, driverSnapshot) {
                  if (driverSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return Scaffold(
                      body: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xffFF0101),
                        ),
                      ),
                    );
                  }

                  if (driverSnapshot.hasData && driverSnapshot.data!.exists) {
                    return DriverHomeScreen();
                  } else {
                    return LoginScreen();
                  }
                },
              );
            }

            final role = userSnapshot.data!['role'];
            if (role == 'customer') {
              return CustomerHomeScreen();
            } else {
              return DriverHomeScreen();
            }
          },
        );
      },
    );
  }
}
