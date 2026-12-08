<?php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

$host = '127.0.0.1';
$db   = 'booking_salon_db';
$user = 'root';
$pass = 'BUGUUU'; // Ganti dengan password root MySQL kamu

try {
    $pdo = new PDO("mysql:host=$host;dbname=$db;charset=utf8mb4", $user, $pass, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
    ]);
} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Gagal koneksi database: ' . $e->getMessage()]);
    exit;
}

$input = json_decode(file_get_contents('php://input'), true);
$username = trim($input['username'] ?? '');

if ($username === '') {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'Username wajib diisi.']);
    exit;
}

$stmt = $pdo->prepare("SELECT id, username, role FROM users WHERE LOWER(username) = LOWER(:username) LIMIT 1");
$stmt->execute([':username' => $username]);
$foundUser = $stmt->fetch(PDO::FETCH_ASSOC);

if ($foundUser) {
    echo json_encode([
        'success' => true,
        'user' => [
            'id'       => (int)$foundUser['id'],
            'username' => $foundUser['username'],
            'role'     => $foundUser['role'],
        ],
    ]);
} else {
    http_response_code(404);
    echo json_encode([
        'success' => false,
        'message' => "Username '$username' tidak terdaftar. Gunakan Rafi, Faqih, atau Bagas.",
    ]);
}