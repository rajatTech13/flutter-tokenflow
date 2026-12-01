import 'package:flutter/material.dart';
import 'home_page.dart';

void main() => runApp(const TokenFlowApp());

class TokenFlowApp extends StatelessWidget {
  const TokenFlowApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'TokenFlow',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
        home: const HomePage(),
      );
}
