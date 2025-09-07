import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DriverWalletScreen extends StatefulWidget {
  @override
  _DriverWalletScreenState createState() => _DriverWalletScreenState();
}

class _DriverWalletScreenState extends State<DriverWalletScreen> {
  final user = FirebaseAuth.instance.currentUser;
  final TextEditingController amountController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final uid = user?.uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text("Wallet"),
          backgroundColor: Color(0xFFFF1010),
        ),
        body: Center(child: Text("No driver logged in")),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text("My Wallet"),
        backgroundColor: Color(0xFFFF1010),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('drivers')
            .doc(uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return Center(child: CircularProgressIndicator());

          int walletBalance = snapshot.data?.get('walletBalance') ?? 0;

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "Wallet Balance",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 10),
                Text(
                  "Rs. $walletBalance",
                  style: TextStyle(
                    fontSize: 30,
                    color: Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 30),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: "Enter amount to add",
                    border: OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () async {
                    int amount = int.tryParse(amountController.text) ?? 0;
                    if (amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Enter a valid amount")),
                      );
                      return;
                    }

                    // Update wallet balance in Firestore
                    await FirebaseFirestore.instance
                        .collection('driver')
                        .doc(uid)
                        .update({
                          'walletBalance': FieldValue.increment(amount),
                        });

                    amountController.clear();

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Rs. $amount added to wallet!")),
                    );
                  },
                  child: Text("Add Money"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFFFF1010),
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                  ),
                ),
                SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    // Add dummy Rs. 1000 for test
                    FirebaseFirestore.instance
                        .collection('driver')
                        .doc(uid)
                        .update({'walletBalance': FieldValue.increment(1000)});
                  },
                  child: Text("Add Rs.1000 for Test"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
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
