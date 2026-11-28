"""
Pydantic schemas for request/response validation
"""

from pydantic import BaseModel, EmailStr, Field, field_validator
from typing import Optional, List
from datetime import datetime
from enum import Enum


# Enums
class RoleEnum(str, Enum):
    STUDENT = "student"
    FACULTY = "faculty"
    MAINTENANCE_STAFF = "maintenance_staff"
    AUTHORITY = "authority"
    ADMIN = "admin"


class StatusEnum(str, Enum):
    REGISTERED = "registered"
    ASSIGNED = "assigned"
    IN_PROGRESS = "in_progress"
    RESOLVED = "resolved"
    CLOSED = "closed"
    REOPENED = "reopened"


class PriorityEnum(str, Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"


class RoomTypeEnum(str, Enum):
    CLASSROOM = "classroom"
    LAB = "lab"
    STAFFROOM = "staffroom"
    OFFICE = "office"
    WASHROOM = "washroom"
    LIFT = "lift"
    STAIRCASE = "staircase"


class AssetCategoryEnum(str, Enum):
    ELECTRICAL = "electrical"
    NETWORK = "network"
    FURNITURE = "furniture"
    EQUIPMENT = "equipment"
    PLUMBING = "plumbing"


class ComplaintCategoryEnum(str, Enum):
    ELECTRICAL = "electrical"
    NETWORK = "network"
    FURNITURE = "furniture"
    CLEANING = "cleaning"
    PLUMBING = "plumbing"
    EQUIPMENT = "equipment"


# Auth Schemas
class UserRegister(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    email: EmailStr
    identifier: str = Field(..., min_length=3, max_length=50, description="USN or Employee ID")
    # bcrypt only uses the first 72 bytes of a password
    password: str = Field(..., min_length=6, max_length=72)
    role: RoleEnum

    @field_validator('identifier')
    @classmethod
    def validate_identifier(cls, v):
        # Remove whitespace
        v = v.strip()
        if not v:
            raise ValueError("Identifier cannot be empty")
        return v


class UserLogin(BaseModel):
    email: EmailStr
    password: str


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: dict


class DeviceTokenCreate(BaseModel):
    token: str = Field(..., min_length=1, max_length=500)
    platform: str = Field(..., pattern="^(android|ios|web)$")


class DeviceTokenRemove(BaseModel):
    token: str = Field(..., min_length=1, max_length=500)


# User Schemas
class UserResponse(BaseModel):
    user_id: int
    name: str
    email: str
    identifier: str
    role: str
    status: str
    created_at: datetime


# Building Schemas
class BuildingResponse(BaseModel):
    building_id: int
    name: str
    total_floors: int
    has_lift: bool


class FloorResponse(BaseModel):
    floor_id: int
    building_id: int
    floor_no: int


class RoomResponse(BaseModel):
    room_id: int
    floor_id: int
    room_no: str
    name: str
    type: RoomTypeEnum
    capacity: Optional[int]
    incharge_id: Optional[int]
    incharge_name: Optional[str] = None


class AssetResponse(BaseModel):
    asset_id: int
    room_id: int
    name: str
    category: AssetCategoryEnum
    installation_date: Optional[datetime]
    working_status: str


# Complaint Schemas
class ComplaintCreate(BaseModel):
    room_id: int
    asset_id: Optional[int] = None
    category: ComplaintCategoryEnum
    description: str = Field(..., min_length=5, max_length=2000)
    priority: PriorityEnum = PriorityEnum.MEDIUM


class ComplaintUpdate(BaseModel):
    priority: Optional[PriorityEnum] = None


class PriorityUpdate(BaseModel):
    priority: PriorityEnum


class UserStatusUpdate(BaseModel):
    status: str = Field(..., pattern="^(active|inactive)$")


class RoomCreate(BaseModel):
    floor_id: int
    room_no: str = Field(..., min_length=1, max_length=20)
    name: str = Field(..., min_length=2, max_length=100)
    type: RoomTypeEnum = RoomTypeEnum.CLASSROOM
    capacity: Optional[int] = 40
    incharge_id: Optional[int] = None


class AssetCreate(BaseModel):
    room_id: int
    name: str = Field(..., min_length=2, max_length=100)
    category: AssetCategoryEnum
    working_status: str = Field("working", pattern="^(working|faulty|under_repair|retired)$")


class AssetStatusUpdate(BaseModel):
    working_status: str = Field(..., pattern="^(working|faulty|under_repair|retired)$")
    status: Optional[StatusEnum] = None
    remarks: Optional[str] = None


class ComplaintAssign(BaseModel):
    staff_id: int
    remarks: Optional[str] = None


class ComplaintStatusUpdate(BaseModel):
    status: StatusEnum
    remarks: Optional[str] = None


class FeedbackCreate(BaseModel):
    rating: int = Field(..., ge=1, le=5)
    comment: Optional[str] = Field(None, max_length=1000)
    accept: bool = Field(..., description="True to close, False to reopen")


class ComplaintResponse(BaseModel):
    complaint_id: int
    description: str
    priority: PriorityEnum
    status: StatusEnum
    escalation_level: int
    created_at: datetime
    updated_at: datetime
    closed_at: Optional[datetime]
    reporter_id: int
    reporter_name: str
    reporter_email: str
    room_id: int
    room_name: str
    room_no: str
    building_name: str
    floor_no: int
    asset_id: Optional[int]
    asset_name: Optional[str]
    category_name: str
    staff_id: Optional[int]
    staff_name: Optional[str]
    staff_email: Optional[str]
    assigned_at: Optional[datetime]
    assignment_remarks: Optional[str]
    rating: Optional[int]
    feedback_comment: Optional[str]
    feedback_given_at: Optional[datetime]


class StatusHistoryResponse(BaseModel):
    history_id: int
    old_status: Optional[str]
    new_status: str
    changed_by: int
    changed_by_name: str
    changed_at: datetime
    remarks: Optional[str]


class ComplaintDetailResponse(BaseModel):
    complaint: ComplaintResponse
    status_history: List[StatusHistoryResponse]
    photos: List[dict]


# NLP Schemas
class NLPSuggestRequest(BaseModel):
    text: str = Field(..., min_length=5, max_length=2000)


class NLPSuggestResponse(BaseModel):
    predicted_category: str
    confidence: float
    suggested_priority: str
    detected_room: Optional[str]
    detected_asset: Optional[str]


# Analytics Schemas
class ComplaintStats(BaseModel):
    total: int
    registered: int
    assigned: int
    in_progress: int
    resolved: int
    closed: int
    reopened: int
    escalated: int


class BuildingStats(BaseModel):
    building_id: int
    building_name: str
    total_complaints: int
    open_complaints: int
    avg_resolution_hours: Optional[float]


class RoomStats(BaseModel):
    room_id: int
    room_no: str
    room_name: str
    building_name: str
    total_complaints: int
    open_complaints: int
    avg_resolution_hours: Optional[float]


class StaffWorkloadResponse(BaseModel):
    user_id: int
    staff_name: str
    active_complaints: int
    resolved_complaints: int
    closed_complaints: int
    avg_resolution_hours: Optional[float]


class RecurringFaultResponse(BaseModel):
    asset_id: int
    asset_name: str
    room_name: str
    building_name: str
    complaint_count: int
    last_complaint_date: datetime
    open_complaint_count: int


# Generic Response
class MessageResponse(BaseModel):
    message: str
    detail: Optional[dict] = None
