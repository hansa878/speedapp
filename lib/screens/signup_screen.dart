import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'customer_home.dart' as customer_home;
import 'driver_home.dart' as driver_home;

class SignupScreen extends StatefulWidget {
  @override
  _SignupScreenState createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  String role = 'customer';
  String vehicleType = 'Car';

  // Controllers
  final nameController = TextEditingController();
  final fatherNameController = TextEditingController();
  final dobController = TextEditingController();
  final cnicController = TextEditingController();
  final phoneController = TextEditingController();
  final addressController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final vehicleRegController = TextEditingController();
  final vehicleModelController = TextEditingController();
  final vehicleYearController = TextEditingController();
  final vehicleColorController = TextEditingController();
  final licenseNumController = TextEditingController();

  // Files
  File? cnicFront, cnicBack, photo, policeCert, licensePic;
  final ImagePicker picker = ImagePicker();
  bool loading = false;

  Future pickImage(String type) async {
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        switch (type) {
          case 'cnicFront':
            cnicFront = File(image.path);
            break;
          case 'cnicBack':
            cnicBack = File(image.path);
            break;
          case 'photo':
            photo = File(image.path);
            break;
          case 'policeCert':
            policeCert = File(image.path);
            break;
          case 'license':
            licensePic = File(image.path);
            break;
        }
      });
    }
  }

  Future<String> uploadFile(File file, String path) async {
    Reference ref = FirebaseStorage.instance.ref().child(path);
    UploadTask task = ref.putFile(file);
    TaskSnapshot snapshot = await task;
    return await snapshot.ref.getDownloadURL();
  }

  void signup() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => loading = true);

    try {
      UserCredential user = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: emailController.text.trim(),
            password: passwordController.text.trim(),
          );
      String uid = user.user!.uid;

      Map<String, dynamic> documents = {};
      if (role == 'driver') {
        documents = {
          'cnicFront': cnicFront != null
              ? await uploadFile(cnicFront!, "drivers/$uid/cnicFront")
              : "",
          'cnicBack': cnicBack != null
              ? await uploadFile(cnicBack!, "drivers/$uid/cnicBack")
              : "",
          'photo': photo != null
              ? await uploadFile(photo!, "drivers/$uid/photo")
              : "",
          'policeCert': policeCert != null
              ? await uploadFile(policeCert!, "drivers/$uid/policeCert")
              : "",
          'license': licensePic != null
              ? await uploadFile(licensePic!, "drivers/$uid/license")
              : "",
        };
      }

      if (role == 'customer') {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fullName': nameController.text,
          'phone': phoneController.text,
          'email': emailController.text,
          'role': role,
          'cnicFront': cnicFront != null
              ? await uploadFile(cnicFront!, "users/$uid/cnicFront")
              : "",
          'cnicBack': cnicBack != null
              ? await uploadFile(cnicBack!, "users/$uid/cnicBack")
              : "",
        });
      } else {
        Map<String, dynamic> vehicleInfo = {
          'registration': vehicleRegController.text,
          'model': vehicleModelController.text,
        };
        if (vehicleType == 'Car') {
          vehicleInfo['color'] = vehicleColorController.text;
          vehicleInfo['year'] = vehicleYearController.text;
        }

        await FirebaseFirestore.instance.collection('drivers').doc(uid).set({
          'name': nameController.text,
          'fatherName': fatherNameController.text,
          'dob': dobController.text,
          'cnicNumber': cnicController.text,
          'phone': phoneController.text,
          'address': addressController.text,
          'email': emailController.text,
          'role': role,
          'vehicleType': vehicleType,
          'vehicleInfo': vehicleInfo,
          'documents': documents,
          'isAvailable': false,
        });
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Signup Successful")));

      if (role == 'customer') {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => customer_home.CustomerHomeScreen(),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => driver_home.DriverHomeScreen(),
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
    setState(() => loading = false);
  }

  Widget buildFilePicker(String label, String type, File? file) {
    return GestureDetector(
      onTap: () => pickImage(type),
      child: Container(
        margin: EdgeInsets.symmetric(vertical: 8),
        padding: EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            file != null
                ? Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green),
                      SizedBox(width: 8),
                      Text("Selected"),
                    ],
                  )
                : Text(label),
            Icon(Icons.upload_file, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget buildTextField(
    String label,
    TextEditingController controller, {
    bool obscure = false,
    List<TextInputFormatter>? inputFormatters,
    VoidCallback? onTap,
    bool readOnly = false,
  }) {
    return Container(
      margin: EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        readOnly: readOnly,
        inputFormatters: inputFormatters,
        validator: (value) {
          if (value == null || value.isEmpty) {
            return 'Please enter $label';
          }
          return null;
        },
        onTap: onTap,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Future<void> _pickDOB() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (pickedDate != null) {
      dobController.text =
          "${pickedDate.day}-${pickedDate.month}-${pickedDate.year}";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          backgroundColor: Color(0xffFF0101),
          appBar: AppBar(
            title: Text("Sign Up"),
            backgroundColor: Color(0xffFF0101),
            elevation: 0,
          ),
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Role Selection
                    Row(
                      children: [
                        Text(
                          "Role: ",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Radio(
                          value: 'customer',
                          groupValue: role,
                          onChanged: (val) =>
                              setState(() => role = val.toString()),
                          activeColor: Colors.white,
                        ),
                        Text("Customer", style: TextStyle(color: Colors.white)),
                        Radio(
                          value: 'driver',
                          groupValue: role,
                          onChanged: (val) =>
                              setState(() => role = val.toString()),
                          activeColor: Colors.white,
                        ),
                        Text("Driver", style: TextStyle(color: Colors.white)),
                      ],
                    ),

                    buildTextField("Full Name", nameController),
                    if (role == 'driver') ...[
                      buildTextField("Father Name", fatherNameController),
                      buildTextField(
                        "Date of Birth",
                        dobController,
                        readOnly: true,
                        onTap: _pickDOB,
                      ),
                      buildTextField(
                        "CNIC Number",
                        cnicController,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
                          LengthLimitingTextInputFormatter(15),
                        ],
                      ),
                      buildTextField("Current Address", addressController),
                      DropdownButtonFormField(
                        value: vehicleType,
                        items: ['Car', 'Rickshaw', 'Bike']
                            .map(
                              (e) => DropdownMenuItem(value: e, child: Text(e)),
                            )
                            .toList(),
                        onChanged: (val) =>
                            setState(() => vehicleType = val.toString()),
                        decoration: InputDecoration(
                          labelText: "Vehicle Type",
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      buildTextField("License Number", licenseNumController),
                      buildTextField(
                        "${vehicleType} Registration Number",
                        vehicleRegController,
                      ),
                      buildTextField(
                        "${vehicleType} Model",
                        vehicleModelController,
                      ),
                      if (vehicleType == 'Car')
                        buildTextField("Car Color", vehicleColorController),
                      if (vehicleType == 'Car')
                        buildTextField("Car Year", vehicleYearController),
                    ],

                    buildTextField("Phone", phoneController),
                    buildTextField("Email", emailController),
                    buildTextField(
                      "Password",
                      passwordController,
                      obscure: true,
                    ),

                    // File pickers
                    buildFilePicker("CNIC Front", "cnicFront", cnicFront),
                    buildFilePicker("CNIC Back", "cnicBack", cnicBack),
                    if (role == 'driver') ...[
                      buildFilePicker("Your Photo", "photo", photo),
                      buildFilePicker(
                        "Police Certificate",
                        "policeCert",
                        policeCert,
                      ),
                      buildFilePicker("Driving License", "license", licensePic),
                    ],

                    SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: signup,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Color(0xffFF0101),
                        minimumSize: Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text("Sign Up", style: TextStyle(fontSize: 18)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Loading overlay
        if (loading)
          Container(
            color: Colors.black54,
            child: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
      ],
    );
  }
}
