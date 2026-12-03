#!/usr/bin/env python3
"""CampusLink v2.0 — Idempotent Cloud Firestore Development Seed Script.

Works against both Firebase Local Emulator Suite (FIRESTORE_EMULATOR_HOST)
and live Firebase projects (GOOGLE_APPLICATION_CREDENTIALS).

Usage:
  FIRESTORE_EMULATOR_HOST=localhost:8080 FIREBASE_PROJECT_ID=campuslink-dev \
    python3 firebase/seed/seed_firestore.py
"""

from __future__ import annotations

import os
from datetime import UTC, datetime

import firebase_admin
from firebase_admin import credentials, firestore


def init_firestore() -> firestore.Client:
    project_id = os.environ.get("FIREBASE_PROJECT_ID", "campuslink-dev")
    if not firebase_admin._apps:
        cred_path = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS")
        if cred_path and os.path.exists(cred_path):
            firebase_admin.initialize_app(
                credentials.Certificate(cred_path),
                {"projectId": project_id},
            )
        else:
            firebase_admin.initialize_app(options={"projectId": project_id})
    return firestore.client()


def seed() -> None:
    db = init_firestore()
    now = datetime.now(UTC)

    universities = [
        {
            "id": "11111111-1111-4111-8111-111111111101",
            "name": "Cairo University",
            "name_ar": "جامعة القاهرة",
            "slug": "cairo-university",
            "country_code": "EG",
            "institution_type": "university",
            "allowed_domains": ["cu.edu.eg", "eng.cu.edu.eg", "fci.cu.edu.eg", "stud.cu.edu.eg"],
            "logo_url": None,
            "is_active": True,
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "11111111-1111-4111-8111-111111111102",
            "name": "King Saud University",
            "name_ar": "جامعة الملك سعود",
            "slug": "king-saud-university",
            "country_code": "SA",
            "institution_type": "university",
            "allowed_domains": ["ksu.edu.sa", "student.ksu.edu.sa"],
            "logo_url": None,
            "is_active": True,
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "11111111-1111-4111-8111-111111111103",
            "name": "Higher Technological Institute",
            "name_ar": "المعهد التكنولوجي العالي",
            "slug": "hti-egypt",
            "country_code": "EG",
            "institution_type": "institute",
            "allowed_domains": ["hti.edu.eg"],
            "logo_url": None,
            "is_active": True,
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "11111111-1111-4111-8111-111111111104",
            "name": "Al-Manar STEM High School",
            "name_ar": "مدرسة المنار الثانوية للمتفوقين",
            "slug": "al-manar-stem-high",
            "country_code": "EG",
            "institution_type": "high_school",
            "allowed_domains": [],
            "logo_url": None,
            "is_active": True,
            "created_at": now,
            "updated_at": now,
        },
    ]

    faculties = [
        {
            "id": "22222222-2222-4222-8222-222222222201",
            "university_id": "11111111-1111-4111-8111-111111111101",
            "name": "Faculty of Computers and Artificial Intelligence",
            "name_ar": "كلية الحاسبات والذكاء الاصطناعي",
            "code": "FCAI",
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "22222222-2222-4222-8222-222222222202",
            "university_id": "11111111-1111-4111-8111-111111111101",
            "name": "Faculty of Engineering",
            "name_ar": "كلية الهندسة",
            "code": "ENG",
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "22222222-2222-4222-8222-222222222203",
            "university_id": "11111111-1111-4111-8111-111111111102",
            "name": "College of Computer and Information Sciences",
            "name_ar": "كلية علوم الحاسب والمعلومات",
            "code": "CCIS",
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "22222222-2222-4222-8222-222222222204",
            "university_id": "11111111-1111-4111-8111-111111111102",
            "name": "College of Medicine",
            "name_ar": "كلية الطب",
            "code": "MED",
            "created_at": now,
            "updated_at": now,
        },
        {
            "id": "22222222-2222-4222-8222-222222222205",
            "university_id": "11111111-1111-4111-8111-111111111104",
            "name": "Science & Mathematics Track",
            "name_ar": "شعبة العلوم والرياضيات",
            "code": "STEM",
            "created_at": now,
            "updated_at": now,
        },
    ]

    resource_categories = [
        {
            "id": "33333333-3333-4333-8333-333333333301",
            "name": "Lecture Summaries",
            "name_ar": "ملخصات المحاضرات",
            "slug": "lecture-summaries",
            "icon": "auto_stories",
            "sort_order": 1,
        },
        {
            "id": "33333333-3333-4333-8333-333333333302",
            "name": "Past Exams & Solutions",
            "name_ar": "امتحانات سابقة وحلولها",
            "slug": "past-exams",
            "icon": "quiz",
            "sort_order": 2,
        },
        {
            "id": "33333333-3333-4333-8333-333333333303",
            "name": "Lecture Slides",
            "name_ar": "شرائح المحاضرات",
            "slug": "slides",
            "icon": "slideshow",
            "sort_order": 3,
        },
        {
            "id": "33333333-3333-4333-8333-333333333304",
            "name": "Textbooks & References",
            "name_ar": "كتب ومراجع أكاديمية",
            "slug": "textbooks",
            "icon": "menu_book",
            "sort_order": 4,
        },
        {
            "id": "33333333-3333-4333-8333-333333333305",
            "name": "Lab & Section Sheets",
            "name_ar": "شيتات المعامل والسكاشن",
            "slug": "lab-sheets",
            "icon": "science",
            "sort_order": 5,
        },
        {
            "id": "33333333-3333-4333-8333-333333333306",
            "name": "Cheat Sheets & Mind Maps",
            "name_ar": "خرائط ذهنية ومراجعات سريعة",
            "slug": "cheat-sheets",
            "icon": "hub",
            "sort_order": 6,
        },
    ]

    courses = [
        {
            "id": "44444444-4444-4444-8444-444444444401",
            "university_id": "11111111-1111-4111-8111-111111111101",
            "faculty_id": "22222222-2222-4222-8222-222222222201",
            "code": "CS214",
            "name": "Data Structures & Algorithms",
            "name_ar": "هياكل البيانات والخوارزميات",
            "credit_hours": 3.0,
            "semester": "Fall 2026",
            "academic_year": "2026-2027",
            "instructor_name": "Dr. Mohamed El-Sayed",
            "created_by": None,
            "created_at": now,
            "updated_at": now,
            "server_updated_at": firestore.SERVER_TIMESTAMP,
            "is_deleted": False,
        },
        {
            "id": "44444444-4444-4444-8444-444444444402",
            "university_id": "11111111-1111-4111-8111-111111111101",
            "faculty_id": "22222222-2222-4222-8222-222222222201",
            "code": "CS316",
            "name": "Database Management Systems",
            "name_ar": "نظم إدارة قواعد البيانات",
            "credit_hours": 3.0,
            "semester": "Fall 2026",
            "academic_year": "2026-2027",
            "instructor_name": "Dr. Salma Hassan",
            "created_by": None,
            "created_at": now,
            "updated_at": now,
            "server_updated_at": firestore.SERVER_TIMESTAMP,
            "is_deleted": False,
        },
        {
            "id": "44444444-4444-4444-8444-444444444404",
            "university_id": "11111111-1111-4111-8111-111111111102",
            "faculty_id": "22222222-2222-4222-8222-222222222203",
            "code": "CSC212",
            "name": "Operating Systems",
            "name_ar": "نظم التشغيل",
            "credit_hours": 3.0,
            "semester": "Fall 2026",
            "academic_year": "2026-2027",
            "instructor_name": "Dr. Fahad Al-Harbi",
            "created_by": None,
            "created_at": now,
            "updated_at": now,
            "server_updated_at": firestore.SERVER_TIMESTAMP,
            "is_deleted": False,
        },
        {
            "id": "44444444-4444-4444-8444-444444444405",
            "university_id": "11111111-1111-4111-8111-111111111104",
            "faculty_id": "22222222-2222-4222-8222-222222222205",
            "code": "PHY301",
            "name": "Modern Physics (Grade 12)",
            "name_ar": "الفيزياء الحديثة (الصف الثالث الثانوي)",
            "credit_hours": 4.0,
            "semester": "Term 1",
            "academic_year": "2026-2027",
            "instructor_name": "Mr. Tarek Nabil",
            "created_by": None,
            "created_at": now,
            "updated_at": now,
            "server_updated_at": firestore.SERVER_TIMESTAMP,
            "is_deleted": False,
        },
    ]

    batch = db.batch()
    for collection_name, items in (
        ("universities", universities),
        ("faculties", faculties),
        ("resource_categories", resource_categories),
        ("courses", courses),
    ):
        for item in items:
            batch.set(db.collection(collection_name).doc(item["id"]), item, merge=True)

    batch.commit()
    print(
        f"Seeded {len(universities)} universities, {len(faculties)} faculties, "
        f"{len(resource_categories)} resource_categories, and {len(courses)} courses."
    )


if __name__ == "__main__":
    seed()
