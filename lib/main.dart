// ignore_for_file: deprecated_member_use, avoid_print, use_build_context_synchronously
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:fftea/fftea.dart';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:intl/intl.dart';                             
import 'package:flutter_local_notifications/flutter_local_notifications.dart'; 

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    home: MainWrapper(),
    debugShowCheckedModeBanner: false,
    themeMode: ThemeMode.dark,
  ));
}

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

class MainWrapper extends StatefulWidget {
  const MainWrapper({super.key});
  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper> {
  bool _showSplash = true;
  @override
  void initState() {
    super.initState();
    _initializeNotifications(); 
    Timer(const Duration(seconds: 3), () {
      setState(() { _showSplash = false; });
    });
  }

  Future<void> _initializeNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('ic_stego_notif');
    const InitializationSettings initializationSettings = InitializationSettings(android: initializationSettingsAndroid);
    await flutterLocalNotificationsPlugin.initialize(initializationSettings);

    // Meminta izin notifikasi untuk Android 13+
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  @override
  Widget build(BuildContext context) {
    return _showSplash ? const SplashUI() : const AcousticScanner();
  }
}

class SplashUI extends StatelessWidget {
  const SplashUI({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF060612),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/logo.png', width: 200, height: 200),
            const SizedBox(height: 30),
            const CircularProgressIndicator(color: Colors.cyanAccent, strokeWidth: 3),
            const SizedBox(height: 20),
            const Text("INITIALIZING PROTOCOL...", style: TextStyle(color: Colors.cyanAccent, fontFamily: 'Courier', letterSpacing: 3.0, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class AcousticScanner extends StatefulWidget {
  const AcousticScanner({super.key});
  @override
  AcousticScannerState createState() => AcousticScannerState();
}

class AcousticScannerState extends State<AcousticScanner> {
  final _audioRecorder = AudioRecorder();
  StreamSubscription<Uint8List>? _micStream;

  final int sampleRate = 44100;
  final int chunkSize = 4410; 

  bool _inRadarView = false; 

  String _binaryBuffer = "";
  String _recentBits = "";
  String _decryptedMessage = "[ SYSTEM STANDBY ]";
  String _rawAscii = "AWAITING AUDIO STREAM...";
  bool _isScanning = false;
  double _currentMagnitude = 0.0;
  final String _aesPassword = "password_rahasia";
  final List<double> _audioBuffer = [];
  
  List<String> _secureMessageLog = [];
  final ScrollController _vaultController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadMessageLog(); 
  }

  Future<void> _loadMessageLog() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _secureMessageLog = prefs.getStringList('message_log') ?? [];
    });
  }

  Future<void> _saveMessageToLog(String cleanMessage) async {
    final prefs = await SharedPreferences.getInstance();
    String timestamp = DateFormat('yyyy-MM-dd  HH:mm:ss').format(DateTime.now());
    String logEntry = "$cleanMessage | $timestamp";
    _secureMessageLog.insert(0, logEntry);
    await prefs.setStringList('message_log', _secureMessageLog);
    setState(() {}); 
  }

  Future<void> _showSecureNotification(String isiPesan) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'stegore_tactical_v3',
      'Tactical Alerts V3',
      channelDescription: 'Protocol status notifications',
      importance: Importance.max, 
      priority: Priority.high,
      ticker: 'ticker', 
      icon: 'ic_stego_notif', 
      color: Colors.redAccent
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(android: androidPlatformChannelSpecifics);
    
    await flutterLocalNotificationsPlugin.show(
      0, 
      '🚨 Anda menerima pesan rahasia', 
      isiPesan, 
      platformChannelSpecifics, 
      payload: 'message_decrypted'
    );
  }

  Future<void> startScanning() async {
    if (await _audioRecorder.hasPermission()) {
      setState(() {
        _isScanning = true;
        _binaryBuffer = "";
        _rawAscii = "SYNCHRONIZING & VOTING BITS...";
        _decryptedMessage = "[ SEARCHING... ]";
      });
      final stream = await _audioRecorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits, sampleRate: 44100, numChannels: 1,
        autoGain: false, echoCancel: false, noiseSuppress: false,
      ));
      _micStream = stream.listen((data) {
        for (int i = 0; i < data.length; i += 2) {
          int sample = (data[i + 1] << 8) | data[i];
          if (sample >= 32768) sample -= 65536;
          _audioBuffer.add(sample.toDouble());
        }
        if (_audioBuffer.length >= chunkSize) {
          processAudioChunk(_audioBuffer.sublist(0, chunkSize));
          _audioBuffer.removeRange(0, chunkSize);
        }
      });
    }
  }

  void processAudioChunk(List<double> chunk) {
    final fft = FFT(chunkSize);
    final spectrum = fft.realFft(chunk);

    int bin1 = ((15000.0 * chunkSize) / sampleRate).round();
    int bin0 = ((14500.0 * chunkSize) / sampleRate).round();

    final val1 = spectrum[bin1];
    double mag1 = math.sqrt((val1.x * val1.x) + (val1.y * val1.y));

    final val0 = spectrum[bin0];
    double mag0 = math.sqrt((val0.x * val0.x) + (val0.y * val0.y));

    double maxMag = math.max(mag1, mag0);

    String currentBit = (mag1 > mag0) ? "1" : "0";
    _binaryBuffer += currentBit;

    if (_binaryBuffer.length > 5000) {
      _binaryBuffer = _binaryBuffer.substring(_binaryBuffer.length - 5000);
    }

    setState(() {
      _currentMagnitude = maxMag;
      _recentBits = _binaryBuffer.length > 64 ? _binaryBuffer.substring(_binaryBuffer.length - 64) : _binaryBuffer;
    });

    attemptFrameSync(_binaryBuffer);
  }

  int findFuzzyPreambleFrom(String bitStream, String target, int maxErrors, int startIndex) {
    if (bitStream.length - startIndex < target.length) return -1;
    for (int i = startIndex; i <= bitStream.length - target.length; i++) {
      int errors = 0;
      for (int j = 0; j < target.length; j++) { if (bitStream[i + j] != target[j]) errors++; }
      if (errors <= maxErrors) return i;
    }
    return -1;
  }

  void attemptFrameSync(String rawBits) {
    if (rawBits.length < 48) return;

    const String preamble = "1010101011111111";

    for (int offset = 0; offset < 3; offset++) {
      String votedBits = "";
      for (int i = offset; i <= rawBits.length - 3; i += 3) {
        int ones = 0;
        if (rawBits[i] == '1') ones++;
        if (rawBits[i+1] == '1') ones++;
        if (rawBits[i+2] == '1') ones++;
        votedBits += (ones >= 2) ? '1' : '0';
      }

      int searchStartIndex = 0;

      while (searchStartIndex <= votedBits.length - preamble.length) {
        int pIndex = findFuzzyPreambleFrom(votedBits, preamble, 1, searchStartIndex);

        if (pIndex != -1) {
          String cleanPayload = votedBits.substring(pIndex + preamble.length);
          int validLen = (cleanPayload.length ~/ 8) * 8;

          if (validLen >= 48) {
            List<int> payloadBytes = [];
            for (int i = 0; i < validLen; i += 8) {
              payloadBytes.add(int.parse(cleanPayload.substring(i, i + 8), radix: 2));
            }

            List<int> keyBytes = sha256.convert(utf8.encode(_aesPassword)).bytes;
            List<int> decryptedBytes = [];
            for (int i = 0; i < payloadBytes.length; i++) {
              decryptedBytes.add(payloadBytes[i] ^ keyBytes[i % keyBytes.length]);
            }

            String decryptedText = utf8.decode(decryptedBytes, allowMalformed: true);
            String printableText = decryptedText.replaceAll(RegExp(r'[^\x20-\x7E]'), '.');

            int maxCharsInBox = 350; 
            setState(() {
              _rawAscii = printableText.length > maxCharsInBox 
                  ? printableText.substring(printableText.length - maxCharsInBox) 
                  : printableText;
            });

            bool isRealMessage = decryptedText.contains(RegExp(r'STE|TEG|TEg'));

            if (isRealMessage) {
              setState(() { _decryptedMessage = "[ DECODING PAYLOAD... ]"; });

              RegExp eofPattern = RegExp(r'\[E[A-Za-z]?[FvV]?\]?');
              if (printableText.contains(eofPattern)) {
                
                int headerIdx = decryptedText.indexOf(RegExp(r'STE|TEG|TEg'));
                String cleanMessage = decryptedText.substring(headerIdx + 6, decryptedText.indexOf(eofPattern));

                _showSecureNotification(cleanMessage);
                _saveMessageToLog(cleanMessage);

                _binaryBuffer = ""; 
                setState(() { 
                  _decryptedMessage = "[ WAITING FOR NEXT TRANSMISSION ]";
                  _rawAscii = "AWAITING AUDIO STREAM...";
                  _recentBits = "";
                });
              }
              return;
            }
          }
          searchStartIndex = pIndex + 1;
        } else {
          break;
        }
      }
    }
  }

  void stopScanning() {
    _micStream?.cancel(); _audioRecorder.stop();
    setState(() { _isScanning = false; _currentMagnitude = 0.0; });
  }

  Widget _buildHomeView() {
    return Column(
      children: [
        const SizedBox(height: 20),
        const Icon(Icons.security_update_warning, color: Colors.cyanAccent, size: 50),
        const SizedBox(height: 10),
        const Text("TACTICAL DASHBOARD", style: TextStyle(color: Colors.cyanAccent, fontSize: 18, fontFamily: 'Courier', fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10), 
            padding: const EdgeInsets.all(16), 
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.cyanAccent.withOpacity(0.5), width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [Icon(Icons.security, color: Colors.greenAccent), SizedBox(width: 10), Text("[ SECURE MESSAGE VAULT ]", style: TextStyle(color: Colors.greenAccent, fontSize: 14, fontFamily: 'Courier', fontWeight: FontWeight.bold))]),
                const SizedBox(height: 10), const Divider(color: Colors.white24, thickness: 1),
                Expanded(child: _secureMessageLog.isEmpty
                    ? const Center(child: Text("Vault empty...\nNo secure transmissions intercepted.", style: TextStyle(color: Colors.grey, fontFamily: 'Courier', height: 1.5), textAlign: TextAlign.center))
                    : ListView.separated(
                        controller: _vaultController, 
                        itemCount: _secureMessageLog.length, 
                        separatorBuilder: (context, index) => const Divider(color: Colors.white12, thickness: 0.5), 
                        itemBuilder: (context, index) {
                          List<String> parts = _secureMessageLog[index].split(' | ');
                          String msg = parts[0];
                          String ts = parts.length > 1 ? parts[1] : "Waktu tidak tercatat";
                          
                          return Padding(padding: const EdgeInsets.all(8.0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(msg, style: const TextStyle(color: Colors.greenAccent, fontSize: 18, fontFamily: 'Courier', height: 1.5)), 
                              const SizedBox(height: 5),
                              Text(ts, style: const TextStyle(color: Colors.grey, fontSize: 11, fontFamily: 'Courier')), 
                          ]));
                      })),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(20.0), 
          child: SizedBox(
            width: double.infinity, height: 60, 
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isScanning ? Colors.orange[800] : Colors.cyan[700], 
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
              ), 
              onPressed: () {
                if (!_isScanning) startScanning();
                setState(() => _inRadarView = true); 
              }, 
              child: Text(
                _isScanning ? "CEK RADAR SCANNER" : "INITIALIZE SCAN", 
                style: const TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5)
              )
            )
          )
        ),
      ],
    );
  }

  Widget _buildRadarView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, left: 10, right: 10),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, color: Colors.cyanAccent),
                onPressed: () => setState(() => _inRadarView = false),
              ),
              const Expanded(child: Text("ACOUSTIC RADAR", style: TextStyle(color: Colors.cyanAccent, fontSize: 16, fontFamily: 'Courier', fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
              const SizedBox(width: 48), 
            ],
          ),
        ),
        
        const SizedBox(height: 20),
        Icon(_isScanning ? Icons.radar : Icons.wifi_tethering_off, color: _isScanning ? Colors.redAccent : Colors.grey[800], size: 50),
        const SizedBox(height: 15),
        Text(_decryptedMessage, style: TextStyle(color: _isScanning ? Colors.redAccent : Colors.cyanAccent, fontSize: 14, fontFamily: 'Courier', fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),

        Expanded(
          child: Container(
            width: double.infinity, 
            margin: const EdgeInsets.symmetric(horizontal: 20), padding: const EdgeInsets.all(15), 
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(8), border: Border.all(color: _isScanning ? Colors.redAccent.withOpacity(0.5) : Colors.grey.withOpacity(0.3), width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text("[ LIVE ASCII STREAM ]", style: TextStyle(color: Colors.orangeAccent, fontSize: 10, fontFamily: 'Courier')),
                const SizedBox(height: 10),
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft, 
                    child: Text(_rawAscii, style: TextStyle(color: _isScanning ? Colors.orange : Colors.grey[800], fontSize: 16, fontFamily: 'Courier', height: 1.4))
                  )
                ),
            ])
          ),
        ),

        const SizedBox(height: 15),
        Text("Signal FSK: ${_currentMagnitude.toStringAsFixed(0)}", style: TextStyle(color: Colors.grey[700], fontFamily: 'Courier', fontSize: 12)),
        
        Container(
          height: 80,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10), 
          child: Text("Data Stream:\n$_recentBits", style: const TextStyle(color: Colors.green, fontFamily: 'Courier', fontSize: 12, letterSpacing: 2.0), textAlign: TextAlign.center)
        ),
        
        Padding(
          padding: const EdgeInsets.all(20.0), 
          child: SizedBox(
            width: double.infinity, height: 60, 
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red[800], shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), 
              onPressed: () {
                stopScanning();
                setState(() => _inRadarView = false); 
              }, 
              child: const Text("ABORT OPERATION", style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.5))
            )
          )
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A12),
      appBar: AppBar(
        title: const Text("Stego Receiver", style: TextStyle(fontFamily: 'Courier', fontWeight: FontWeight.bold, color: Colors.cyanAccent)), 
        backgroundColor: Colors.black, elevation: 5, centerTitle: true
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _inRadarView ? _buildRadarView() : _buildHomeView(),
        ),
      ),
    );
  }
}