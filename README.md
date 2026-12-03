# MV Committee Assistant 
A private, internal management app for the Mayur Vihar Mitra Mandal to streamline event planning and financial tracking.

---

## 🎯 About The Project

This project was started to solve the recurring challenges faced by the society's youth committee in organizing annual festivals. The goal is to replace manual tracking via notebooks and old chat messages with a centralized, digital tool. This app serves as the "institutional memory" for all events, ensuring that planning for festivals like Ganpati and Holi is efficient, transparent, and built upon the learnings from previous years.

## ✨ Key Features

* **💰 Finance Management**: Track event budgets, log expenses in real-time with receipt uploads, and view a live dashboard of remaining funds.
* **🎉 Event Planning**: 
    * Create events from templates.
    * Clone previous years' events to kickstart planning.
    * A specialized, multi-day planner for the 7-day Ganpati festival.
    * Simple checklists for smaller festivals.
* **👥 Role-Based Access Control**: An admin system with `Editor` and `Viewer` roles to control who can add or modify data.
* **🗂️ Data & Document Hub**: A central place to store vendor contact information and important documents.
* **🌐 Works offline for viewing:** recently loaded data and viewed receipt photos stay available without internet. Adding or editing needs a connection, so nothing is ever saved twice.
* **📜 Audit Trail**: A complete history of who made what changes and when for full transparency.

## 🛠️ Technology Stack

* **Framework**: [Flutter](https://flutter.dev/)
* **Language**: [Dart](https://dart.dev/)
* **Backend**: [Firebase](https://firebase.google.com/)
    * **Authentication**: For secure user logins.
    * **Cloud Firestore**: As the primary NoSQL database.
    * **Firebase Storage**: For uploading and storing receipt images.

## 🚀 Getting Started

To get a local copy up and running, follow these simple steps.

### Prerequisites

* Ensure you have the [Flutter SDK](https://docs.flutter.dev/get-started/install) installed.
* You will need a Firebase project. You can create one for free.

### Installation

1.  **Clone the repo**
    ```sh
    git clone [https://github.com/KshitijSiya/MV_App.git](https://github.com/KshitijSiya/MV_App.git)
    # Replace with your actual repo URL
    ```
2.  **Navigate to the project directory**
    ```sh
    cd mv_app
    ```
3.  **Install pub packages**
    ```sh
    flutter pub get
    ```
4.  **Connect to your Firebase Project**
    * Make sure you have the Firebase CLI installed (`npm install -g firebase-tools`).
    * Log in with `firebase login`.
    * Activate the FlutterFire CLI with `dart pub global activate flutterfire_cli`.
    * Run the configure command and follow the prompts:
    ```sh
    flutterfire configure
    ```
5.  **Run the app**
    ```sh
    flutter run
    ```

---