<?php
/**
 * Technician · replace the meter of an accepted REPLACEMENT job   [project.pdf §2.3 p.8; UC-11]   sp_ReplaceMeter
 * One transaction in the database: the old meter becomes REMOVED (its readings, aggregates and bills stay on the
 * premise) and the new meter is registered PENDING on the same premise and transformer. Next steps: the 3 certificates
 * (meter-certificates.php), then the officer confirms the new meter, then the technician completes the job.
 */
declare(strict_types=1);

require __DIR__ . '/../../src/bootstrap.php';

use Mdms\{Auth, Csrf, Db, DbError, View};

Auth::requireRole('TECHNICIAN');

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    Csrf::verify();
}

$intOptions = ['options' => ['min_range' => 1, 'max_range' => 2147483647]];
$jobId = filter_input(INPUT_GET, 'id', FILTER_VALIDATE_INT, $intOptions);
if ($jobId === false || $jobId === null) {
    View::fail(400, 'Invalid job', 'Select a replacement job from My Jobs.');
}

// the job, from the technician's own open jobs (the procedure only returns jobs assigned to this technician)
try {
    $job = null;
    foreach (Db::rows('sp_ListMyWorkOrders', [null, 1, 500]) as $row) {
        if ((int) $row['work_order_id'] === $jobId) {
            $job = $row;
            break;
        }
    }
} catch (DbError $error) {
    View::fail($error->httpStatus(), 'Job unavailable', $error->getUserMessage());
}
if ($job === null || $job['work_type'] !== 'REPLACEMENT' || $job['meter_id'] === null
    || !in_array($job['status'], ['ACCEPTED', 'IN_PROGRESS'], true)) {
    View::fail(400, 'Replacement unavailable', 'Accept a replacement job before replacing its meter.');
}

$oldId = (int) $job['meter_id'];
try {
    $old = Db::rows('sp_GetMeter', [$oldId])[0] ?? null;
} catch (DbError $error) {
    View::fail($error->httpStatus(), 'Meter unavailable', $error->getUserMessage());
}
if ($old === null) {
    View::fail(404, 'Meter unavailable', 'The meter of this job could not be found.');
}

$communications = ['CELLULAR', 'NB_IOT', 'PLC'];
$fields = ['serial_number' => '', 'network_id' => '', 'firmware_version' => '',
    'communication_type' => (string) $old['communication_type'],
    'latitude' => (string) $old['latitude'], 'longitude' => (string) $old['longitude'],
    'meter_type_id' => (string) $old['meter_type_id']];
$formError = null;
$dbError = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST' && $old['status'] !== 'REMOVED') {
    foreach ($fields as $name => $value) {
        $fields[$name] = trim((string) filter_input(INPUT_POST, $name));
    }
    $latitude = filter_var($fields['latitude'], FILTER_VALIDATE_FLOAT);
    $longitude = filter_var($fields['longitude'], FILTER_VALIDATE_FLOAT);
    $meterType = filter_var($fields['meter_type_id'], FILTER_VALIDATE_INT, $intOptions);

    if (preg_match('/\A[ -~]{1,50}\z/', $fields['serial_number']) !== 1
        || preg_match('/\A[ -~]{1,60}\z/', $fields['network_id']) !== 1
        || preg_match('/\A[ -~]{1,30}\z/', $fields['firmware_version']) !== 1
        || !in_array($fields['communication_type'], $communications, true)
        || $latitude === false || $latitude < -90 || $latitude > 90
        || $longitude === false || $longitude < -180 || $longitude > 180
        || $meterType === false) {
        $formError = 'Enter valid meter identifiers, firmware, communication type, coordinates and meter type.';
    } else {
        try {
            $new = Db::row('sp_ReplaceMeter', [
                $jobId, $oldId, $fields['serial_number'], $fields['network_id'], $fields['firmware_version'],
                $fields['communication_type'], $latitude, $longitude, $meterType, null,
            ]);
            $newId = (int) $new['meter_id'];
            $_SESSION['replaced_meters'][$jobId] = $newId;   // to find the new meter again from this page
            View::flash('ok', 'Meter #' . $oldId . ' removed; new meter #' . $newId
                . ' registered and pending approval. Upload its 3 certificates.');
            header('Location: ' . View::url('/technician/meter-certificates.php?id=' . $newId), true, 303);
            exit;
        } catch (DbError $error) {
            $dbError = $error;
        }
    }
}

View::header('Replace meter for job #' . $jobId);
?>
<p><a href="<?= View::base() ?>/technician/">Back to My Jobs</a></p>
<h2>Meter to replace</h2>
<dl>
    <dt>Meter</dt><dd>#<?= View::h($old['meter_id']) ?> · <?= View::h($old['serial_number']) ?> · <?= View::h($old['network_id']) ?></dd>
    <dt>Status</dt><dd><?= View::h($old['status']) ?></dd>
    <dt>In service since (UTC)</dt><dd><?= View::h($old['activated_at'] ?? $old['installed_at']) ?></dd>
    <dt>Firmware</dt><dd><?= View::h($old['firmware_version']) ?></dd>
    <dt>Type</dt><dd><?= View::h($old['type_name']) ?> (#<?= View::h($old['meter_type_id']) ?>)</dd>
    <dt>Premise</dt><dd><?= View::h($old['premise_address']) ?>, <?= View::h($old['district']) ?></dd>
    <dt>Transformer</dt><dd><?= View::h($old['transformer_name']) ?> (the new meter keeps it)</dd>
</dl>
<?php if ($old['status'] === 'REMOVED'): ?>
    <?php $newId = $_SESSION['replaced_meters'][$jobId] ?? null; ?>
    <p class="flash ok" role="status">This meter was already replaced on <?= View::h($old['removed_at']) ?> UTC.
        <?php if ($newId !== null): ?>
            <a href="<?= View::base() ?>/technician/meter-certificates.php?id=<?= View::h($newId) ?>">Certificates of the new meter #<?= View::h($newId) ?></a>
        <?php endif; ?>
    </p>
<?php else: ?>
    <?php if ($formError !== null): ?>
        <p class="flash error" role="alert"><?= View::h($formError) ?></p>
    <?php endif; ?>
    <?php if ($dbError !== null): ?>
        <?php View::error($dbError); ?>
    <?php endif; ?>
    <h2>New meter</h2>
    <p>The old meter becomes REMOVED; its readings, aggregates and bills stay with the premise. The new meter starts as PENDING until an officer confirms its certificates.</p>
    <form method="post" action="<?= View::base() ?>/technician/replace-meter.php?id=<?= View::h($jobId) ?>" class="card">
        <?= Csrf::field() ?>
        <label>Serial number <input name="serial_number" maxlength="50" value="<?= View::h($fields['serial_number']) ?>" required></label>
        <label>Network ID <input name="network_id" maxlength="60" value="<?= View::h($fields['network_id']) ?>" required></label>
        <label>Firmware version <input name="firmware_version" maxlength="30" value="<?= View::h($fields['firmware_version']) ?>" required></label>
        <label>Communication type
            <select name="communication_type" required>
                <?php foreach ($communications as $type): ?>
                    <option value="<?= View::h($type) ?>" <?= $fields['communication_type'] === $type ? 'selected' : '' ?>><?= View::h($type) ?></option>
                <?php endforeach; ?>
            </select>
        </label>
        <label>Latitude <input name="latitude" type="number" min="-90" max="90" step="0.000001" value="<?= View::h($fields['latitude']) ?>" required></label>
        <label>Longitude <input name="longitude" type="number" min="-180" max="180" step="0.000001" value="<?= View::h($fields['longitude']) ?>" required></label>
        <label>Meter type ID <input name="meter_type_id" type="number" min="1" value="<?= View::h($fields['meter_type_id']) ?>" required></label>
        <button type="submit">Replace meter</button>
    </form>
<?php endif; ?>
<?php View::footer(); ?>
