import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/campus.dart';
import '../models/nlp_result.dart';
import '../services/api_service.dart';
import '../services/photo_service.dart';

class CreateComplaintScreen extends StatefulWidget {
  const CreateComplaintScreen({super.key});

  @override
  State<CreateComplaintScreen> createState() => _CreateComplaintScreenState();
}

class _CreateComplaintScreenState extends State<CreateComplaintScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();

  List<Building> _buildings = [];
  List<Floor> _floors = [];
  List<Room> _rooms = [];
  List<Asset> _assets = [];

  Building? _selectedBuilding;
  Floor? _selectedFloor;
  Room? _selectedRoom;
  Asset? _selectedAsset;

  static const _autoApplyThreshold = 0.60;
  String? _selectedCategory = 'electrical';
  String _selectedPriority = 'medium';

  final List<String> _categories = [
    'electrical',
    'network',
    'furniture',
    'cleaning',
    'plumbing',
    'equipment',
  ];

  final List<String> _priorities = ['low', 'medium', 'high'];

  // Image state for cross-platform (bytes + filename)
  Uint8List? _imageBytes;
  String? _imageName;
  final ImagePicker _picker = ImagePicker();

  bool _isLoadingCampus = true;
  bool _isSubmitting = false;
  bool _isSuggestingNLP = false;
  NLPSuggestion? _nlpSuggestion;

  @override
  void initState() {
    super.initState();
    _loadBuildings();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadBuildings() async {
    setState(() => _isLoadingCampus = true);
    try {
      final list = await ApiService.getBuildings();
      setState(() {
        _buildings = list;
        if (_buildings.isNotEmpty) {
          _selectedBuilding = _buildings.first;
          _loadFloors(_selectedBuilding!.buildingId);
        }
      });
    } finally {
      setState(() => _isLoadingCampus = false);
    }
  }

  Future<void> _loadFloors(int buildingId) async {
    final list = await ApiService.getFloors(buildingId);
    setState(() {
      _floors = list;
      _selectedFloor = _floors.isNotEmpty ? _floors.first : null;
      _rooms = [];
      _selectedRoom = null;
      _assets = [];
      _selectedAsset = null;
    });
    if (_selectedFloor != null) {
      _loadRooms(_selectedFloor!.floorId);
    }
  }

  Future<void> _loadRooms(int floorId) async {
    final list = await ApiService.getRooms(floorId);
    setState(() {
      _rooms = list;
      _selectedRoom = _rooms.isNotEmpty ? _rooms.first : null;
      _assets = [];
      _selectedAsset = null;
    });
    if (_selectedRoom != null) {
      _loadAssets(_selectedRoom!.roomId);
    }
  }

  Future<void> _loadAssets(int roomId) async {
    final list = await ApiService.getAssets(roomId);
    setState(() {
      _assets = list;
      _selectedAsset = null; // optional
    });
  }

  /// Long room names wrap to a second line instead of overflowing the field.
  Widget _dropdownText(String text) {
    return Text(text, maxLines: 2, overflow: TextOverflow.ellipsis);
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await pickComplaintPhoto(_picker, source);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _imageBytes = bytes;
          _imageName = picked.name;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<void> _runNLPSuggestion() async {
    final text = _descriptionController.text.trim();
    if (text.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter at least 5 characters for AI analysis')),
      );
      return;
    }

    setState(() => _isSuggestingNLP = true);
    final suggestion = await ApiService.getNLPSuggestion(text);
    if (!mounted) return;
    setState(() => _isSuggestingNLP = false);
    if (_descriptionController.text.trim() != text) return;
    if (suggestion == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('AI suggestions are unavailable. Please choose the category and priority yourself.')),
      );
      return;
    }

    final category = suggestion.predictedCategory.toLowerCase();
    final priority = suggestion.suggestedPriority.toLowerCase();
    setState(() {
      _nlpSuggestion = suggestion;
      _selectedCategory = suggestion.confidence >= _autoApplyThreshold &&
              _categories.contains(category)
          ? category
          : null;
      if (_priorities.contains(priority)) _selectedPriority = priority;
    });
  }

  Widget _categoryReview(NLPSuggestion suggestion) {
    final category = suggestion.predictedCategory.toLowerCase();
    final available = suggestion.confidence > 0 && _categories.contains(category);
    final percent = (suggestion.confidence * 100).toStringAsFixed(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(available
            ? 'Suggested category: $category ($percent% confidence)'
            : 'Choose a category manually.'),
        Text('Suggested priority: ${suggestion.suggestedPriority}'),
        if (_selectedCategory == null && available) ...[
          const Text('Please confirm this suggestion or select another category below.'),
          OutlinedButton(
            onPressed: () => setState(() => _selectedCategory = category),
            child: Text('Confirm $category'),
          ),
        ],
        if (_selectedCategory != null)
          Text('Selected category: $_selectedCategory'),
      ],
    );
  }

  Future<void> _submitComplaint() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRoom == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a valid Room')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final res = await ApiService.createComplaint(
      roomId: _selectedRoom!.roomId,
      assetId: _selectedAsset?.assetId,
      category: _selectedCategory!,
      description: _descriptionController.text.trim(),
      priority: _selectedPriority,
    );

    if (res['success'] == true) {
      final complaint = res['complaint'];
      final complaintId = complaint.complaintId as int;

      // Upload photo if selected
      var photoFailed = false;
      if (_imageBytes != null && _imageName != null) {
        photoFailed = !await ApiService.uploadPhoto(
          complaintId: complaintId,
          bytes: _imageBytes!,
          filename: _imageName!,
          photoType: 'report',
        );
      }

      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(photoFailed
                ? 'Complaint #$complaintId registered, but the photo could not be uploaded.'
                : 'Complaint #$complaintId registered successfully!'),
            backgroundColor: photoFailed ? Colors.orange.shade800 : Colors.green.shade700,
          ),
        );
        Navigator.pop(context, true);
      }
    } else {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['error'] ?? 'Submission failed'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Register New Complaint'),
      ),
      body: _isLoadingCampus
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Description & NLP Section
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    const Text(
                                      'Complaint Description',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    OutlinedButton.icon(
                                      icon: _isSuggestingNLP
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            )
                                          : const Icon(Icons.auto_awesome, size: 16),
                                      label: const Text('AI Detect', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.teal.shade800,
                                        side: BorderSide(color: Colors.teal.shade300),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: _isSuggestingNLP || _isSubmitting ? null : _runNLPSuggestion,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _descriptionController,
                                  onChanged: (_) {
                                    if (_nlpSuggestion != null) {
                                      setState(() => _nlpSuggestion = null);
                                    }
                                  },
                                  maxLines: 4,
                                  decoration: InputDecoration(
                                    hintText: 'Describe the issue (e.g., Projector display flickering in Classroom 101)...',
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  validator: (v) {
                                    if (v == null || v.trim().length < 10) {
                                      return 'Please provide at least 10 characters';
                                    }
                                    return null;
                                  },
                                ),
                                if (_nlpSuggestion != null) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.teal.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.teal.shade200),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _categoryReview(_nlpSuggestion!),
                                        if (_nlpSuggestion!.detectedRoom != null)
                                          Text(
                                            '• Detected Room: ${_nlpSuggestion!.detectedRoom}',
                                            style: TextStyle(fontSize: 11, color: Colors.teal.shade800),
                                          ),
                                        if (_nlpSuggestion!.detectedAsset != null)
                                          Text(
                                            '• Detected Asset: ${_nlpSuggestion!.detectedAsset}',
                                            style: TextStyle(fontSize: 11, color: Colors.teal.shade800),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Cascading Location Selectors
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, color: Colors.indigo),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Location & Equipment',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),

                                // Building
                                DropdownButtonFormField<Building>(
                                  isExpanded: true,
                                  isDense: false,
                                  value: _selectedBuilding,
                                  decoration: const InputDecoration(
                                    labelText: 'Building',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _buildings.map((b) {
                                    return DropdownMenuItem(value: b, child: _dropdownText(b.name));
                                  }).toList(),
                                  onChanged: (b) {
                                    if (b != null) {
                                      setState(() => _selectedBuilding = b);
                                      _loadFloors(b.buildingId);
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),

                                // Floor
                                DropdownButtonFormField<Floor>(
                                  isExpanded: true,
                                  isDense: false,
                                  value: _selectedFloor,
                                  decoration: const InputDecoration(
                                    labelText: 'Floor',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _floors.map((f) {
                                    return DropdownMenuItem(value: f, child: Text(f.displayName));
                                  }).toList(),
                                  onChanged: (f) {
                                    if (f != null) {
                                      setState(() => _selectedFloor = f);
                                      _loadRooms(f.floorId);
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),

                                // Room
                                // isDense is off so the field grows: dense mode clips a wrapped name to one line
                                DropdownButtonFormField<Room>(
                                  isExpanded: true,
                                  isDense: false,
                                  value: _selectedRoom,
                                  decoration: const InputDecoration(
                                    labelText: 'Room',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _rooms.map((r) {
                                    // Name only: building and floor are already chosen, and names
                                    // such as "Lab 12" or "Classroom 001" already carry the number
                                    return DropdownMenuItem(value: r, child: _dropdownText(r.name));
                                  }).toList(),
                                  onChanged: (r) {
                                    if (r != null) {
                                      setState(() => _selectedRoom = r);
                                      _loadAssets(r.roomId);
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),

                                // Asset (Optional)
                                DropdownButtonFormField<Asset?>(
                                  isExpanded: true,
                                  isDense: false,
                                  value: _selectedAsset,
                                  decoration: const InputDecoration(
                                    labelText: 'Asset / Device (Optional)',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: [
                                    DropdownMenuItem<Asset?>(
                                      value: null,
                                      child: _dropdownText('None / General Room Fault'),
                                    ),
                                    ..._assets.map((a) {
                                      return DropdownMenuItem<Asset?>(
                                        value: a,
                                        child: _dropdownText('${a.name} (${a.category})'),
                                      );
                                    }),
                                  ],
                                  onChanged: (a) => setState(() => _selectedAsset = a),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Category & Priority
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.tune, color: Colors.indigo),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Classification',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  value: _selectedCategory,
                                  validator: (value) => value == null
                                      ? 'Confirm or choose a category'
                                      : null,
                                  decoration: const InputDecoration(
                                    labelText: 'Category',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _categories.map((c) {
                                    return DropdownMenuItem(
                                      value: c,
                                      child: _dropdownText(c[0].toUpperCase() + c.substring(1)),
                                    );
                                  }).toList(),
                                  onChanged: (c) {
                                    if (c != null) setState(() => _selectedCategory = c);
                                  },
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  value: _selectedPriority,
                                  decoration: const InputDecoration(
                                    labelText: 'Priority Level',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _priorities.map((p) {
                                    return DropdownMenuItem(
                                      value: p,
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.circle,
                                            size: 12,
                                            color: p == 'high'
                                                ? Colors.red
                                                : p == 'medium'
                                                    ? Colors.amber
                                                    : Colors.green,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(p[0].toUpperCase() + p.substring(1)),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (p) {
                                    if (p != null) setState(() => _selectedPriority = p);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Photo Upload (Universal Web & Mobile)
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.camera_alt_outlined, color: Colors.indigo),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Attach Photo (Optional)',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (_imageBytes != null) ...[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      _imageBytes!,
                                      height: 180,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _imageName ?? 'image.jpg',
                                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      TextButton.icon(
                                        icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                                        label: const Text('Remove', style: TextStyle(color: Colors.red)),
                                        onPressed: () => setState(() {
                                          _imageBytes = null;
                                          _imageName = null;
                                        }),
                                      ),
                                    ],
                                  ),
                                ] else ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(Icons.photo_library_outlined),
                                          label: const Text('From Gallery'),
                                          onPressed: () => _pickImage(ImageSource.gallery),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          icon: const Icon(Icons.camera_alt_outlined),
                                          label: const Text('Take Photo'),
                                          onPressed: () => _pickImage(ImageSource.camera),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Submit Button
                        ElevatedButton(
                          onPressed: _isSubmitting || _isSuggestingNLP ? null : _submitComplaint,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text(
                                  'Submit Complaint',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
