import 'package:flutter/material.dart';
import '../models/complaint.dart';
import '../services/api_service.dart';

class ComplaintsProvider extends ChangeNotifier {
  List<Complaint> _complaints = [];
  bool _isLoading = false;
  String? _statusFilter;
  String? _priorityFilter;
  bool _myRooms = false;
  bool _escalated = false;
  String? _errorMessage;

  List<Complaint> get complaints => _complaints;
  bool get isLoading => _isLoading;
  String? get statusFilter => _statusFilter;
  String? get priorityFilter => _priorityFilter;
  bool get myRooms => _myRooms;
  bool get escalated => _escalated;
  String? get errorMessage => _errorMessage;

  Future<void> fetchComplaints() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _complaints = await ApiService.getComplaints(
        status: _statusFilter,
        priority: _priorityFilter,
        myRooms: _myRooms ? true : null,
        escalated: _escalated ? true : null,
      );
    } catch (e) {
      _errorMessage = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  void setStatusFilter(String? status) {
    _statusFilter = status;
    fetchComplaints();
  }

  void setPriorityFilter(String? priority) {
    _priorityFilter = priority;
    fetchComplaints();
  }

  void setScope({bool myRooms = false, bool escalated = false}) {
    _myRooms = myRooms;
    _escalated = escalated;
    fetchComplaints();
  }
}

