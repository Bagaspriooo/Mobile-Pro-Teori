<?php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, DELETE, OPTIONS');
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

$method = $_SERVER['REQUEST_METHOD'];

// 1. GET: Ambil daftar booking (Admin lihat semua, Pengguna lihat miliknya)
if ($method === 'GET') {
    $username = trim($_GET['username'] ?? '');
    $role     = trim($_GET['role'] ?? 'Admin');

    if ($role === 'Pengguna' && $username !== '') {
        $stmt = $pdo->prepare("SELECT * FROM bookings WHERE LOWER(username) = LOWER(:username) ORDER BY created_at DESC");
        $stmt->execute([':username' => $username]);
    } else {
        $stmt = $pdo->query("SELECT * FROM bookings ORDER BY created_at DESC");
    }

    $data = $stmt->fetchAll(PDO::FETCH_ASSOC);
    echo json_encode(['success' => true, 'data' => $data]);
    exit;
}

// 2. POST: Simpan booking baru
if ($method === 'POST') {
    $input = json_decode(file_get_contents('php://input'), true);

    $username    = trim($input['username'] ?? '');
    $role        = trim($input['role'] ?? 'Pengguna');
    $serviceName = trim($input['service_name'] ?? '');
    $stylistName = trim($input['stylist_name'] ?? '');
    $bookingDate = trim($input['booking_date'] ?? '');
    $timeSlot    = trim($input['time_slot'] ?? '');
    $duration    = (int)($input['duration_minutes'] ?? 60);
    $price       = (float)($input['price'] ?? 0);
    $eventId     = $input['google_calendar_event_id'] ?? null;

    if ($username === '' || $serviceName === '' || $stylistName === '' || $bookingDate === '' || $timeSlot === '') {
        http_response_code(400);
        echo json_encode(['success' => false, 'message' => 'Data booking belum lengkap.']);
        exit;
    }

    try {
        $pdo->beginTransaction();

        $bookingCode = 'BKG-' . time();
        $stmt = $pdo->prepare("
            INSERT INTO bookings
                (booking_code, username, role, service_name, stylist_name, booking_date, time_slot, duration_minutes, price, status, google_calendar_event_id)
            VALUES
                (:code, :username, :role, :service, :stylist, :bdate, :tslot, :dur, :price, 'Confirmed', :evid)
        ");

        $stmt->execute([
            ':code'     => $bookingCode,
            ':username' => $username,
            ':role'     => $role,
            ':service'  => $serviceName,
            ':stylist'  => $stylistName,
            ':bdate'    => $bookingDate,
            ':tslot'    => $timeSlot,
            ':dur'      => $duration,
            ':price'    => $price,
            ':evid'     => $eventId,
        ]);

        $pdo->commit();
        echo json_encode([
            'success'    => true,
            'booking_id' => $bookingCode,
            'message'    => 'Reservasi berhasil disimpan ke database.',
        ]);
    } catch (PDOException $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        if ($e->getCode() === '23000') {
            http_response_code(409);
            echo json_encode([
                'success' => false,
                'message' => "Jadwal bentrok! Slot $timeSlot untuk $stylistName pada $bookingDate sudah dipesan.",
            ]);
        } else {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Kesalahan database: ' . $e->getMessage()]);
        }
    }
    exit;
}

// 3. DELETE: Batalkan booking
if ($method === 'DELETE') {
    $bookingId = $_GET['booking_id'] ?? '';
    if ($bookingId === '') {
        http_response_code(400);
        echo json_encode(['success' => false, 'message' => 'booking_id wajib diisi.']);
        exit;
    }

    $stmt = $pdo->prepare("DELETE FROM bookings WHERE booking_code = :code");
    $stmt->execute([':code' => $bookingId]);

    echo json_encode(['success' => true, 'message' => 'Reservasi berhasil dihapus dari database.']);
    exit;
}