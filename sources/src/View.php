<?php
declare(strict_types=1);

namespace Mdms;

/**
 * The shared layout and the output helpers. Every value printed into HTML goes through View::h().
 *
 * Page skeleton:
 *     require __DIR__ . '/../../src/bootstrap.php';
 *     Mdms\Auth::requireRole('CONSUMER');
 *     Mdms\View::header('My premises');
 *     ... HTML, every value as <?= Mdms\View::h($value) ?> ...
 *     Mdms\View::footer();
 */
final class View
{
    /** Extra Content-Security-Policy sources a page needs (e.g. the Leaflet map: img-src tiles). */
    public static array $cspExtra = [];

    /** HTML-escape. Use for EVERY value that comes from the database, the request or the session. */
    public static function h(mixed $value): string
    {
        return htmlspecialchars((string) ($value ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    }

    private static ?string $base = null;

    /**
     * The URL prefix of the application: '' when public/ is the site root, '/~ichara09/mdms' when it is served from a
     * sub-folder (setting BASE_PATH). Only letters, digits and _ . ~ - are allowed, so it never needs escaping;
     * an invalid value is ignored (and logged) instead of producing broken links.
     */
    public static function base(): string
    {
        if (self::$base === null) {
            $base = rtrim(trim(Config::get('BASE_PATH')), '/');
            if ($base !== '' && preg_match('#^(?:/[A-Za-z0-9_.~-]+)+$#', $base) !== 1) {
                error_log('[MDMS] BASE_PATH ignored: it must look like /~user/mdms');
                $base = '';
            }
            self::$base = $base;
        }
        return self::$base;
    }

    /**
     * Full URL path of an application path ('/consumer/bills.php' -> '/~ichara09/mdms/consumer/bills.php').
     * Raw, for header('Location: ...') and JSON; in HTML use href(). Pass application paths only, never one that
     * already went through url().
     */
    public static function url(string $path): string
    {
        return str_starts_with($path, '/') && !str_starts_with($path, '//') ? self::base() . $path : $path;
    }

    /** url() escaped for an HTML attribute: href="<?= View::href('/consumer/') ?>". */
    public static function href(string $path): string
    {
        return self::h(self::url($path));
    }

    private static function securityHeaders(): void
    {
        if (headers_sent()) {
            return;
        }
        $csp = ['default-src' => ["'self'"], 'img-src' => ["'self'", 'data:'], 'style-src' => ["'self'"],
                'script-src' => ["'self'"], 'frame-ancestors' => ["'none'"], 'form-action' => ["'self'"], 'base-uri' => ["'self'"]];
        foreach (self::$cspExtra as $directive => $sources) {
            $csp[$directive] = array_merge($csp[$directive] ?? [], (array) $sources);
        }
        $line = [];
        foreach ($csp as $d => $s) {
            $line[] = $d . ' ' . implode(' ', array_unique($s));
        }
        header('Content-Security-Policy: ' . implode('; ', $line));
        header('X-Content-Type-Options: nosniff');
        header('X-Frame-Options: DENY');
        if (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') {
            header('Strict-Transport-Security: max-age=31536000');
        }
        header('Referrer-Policy: same-origin');
        header('Cache-Control: no-store');
    }

    /** One-time messages that survive a redirect: Flash after a POST, shown on the next page. */
    public static function flash(string $type, string $message): void
    {
        $_SESSION['flash'][] = ['type' => $type === 'error' ? 'error' : 'ok', 'msg' => $message];
    }

    /** Titles of the menu groups in the side menu, by area folder; "account" is shown last. */
    private const AREA_TITLES = [
        'consumer' => 'Consumer', 'technician' => 'Field work', 'dso' => 'Telemetry & VEE', 'tso' => 'Grid',
        'market' => 'Market', 'staff' => 'Administration', 'account' => 'My account',
    ];

    /** True while a page with the side menu is open, so footer() closes the right elements. */
    private static bool $shell = false;

    public static function header(string $title): void
    {
        self::securityHeaders();
        header('Content-Type: text/html; charset=UTF-8');
        $loggedIn = Auth::check();
        echo '<!doctype html><html lang="en"><head><meta charset="utf-8">'
           . '<meta name="viewport" content="width=device-width, initial-scale=1">'
           . '<title>' . self::h($title) . ' · MDMS-Cy</title>'
           . '<link rel="stylesheet" href="' . self::href('/assets/style.css') . '"></head>'
           . '<body class="' . ($loggedIn ? 'app' : 'guest') . '">';
        self::$shell = $loggedIn;
        if ($loggedIn) {
            self::sideMenu(Menu::forRole(Auth::role()));
            echo '<div class="page">';
        } else {
            echo '<header class="top"><a class="brand" href="' . self::href('/home.php') . '">MDMS-Cy</a></header>';
        }
        echo '<main><h1>' . self::h($title) . '</h1>';
        foreach ($_SESSION['flash'] ?? [] as $f) {
            echo '<p class="flash ' . self::h($f['type']) . '" role="status">' . self::h($f['msg']) . '</p>';
        }
        unset($_SESSION['flash']);
    }

    /** The side menu of a logged-in user: brand, Home, the entries grouped by area, the user and Log out. */
    private static function sideMenu(array $items): void
    {
        $current = (string) parse_url((string) ($_SERVER['REQUEST_URI'] ?? ''), PHP_URL_PATH);
        $link = static function (string $href, string $label) use ($current): string {
            $active = $href === $current || (str_ends_with($href, '/') && $current === $href . 'index.php');
            return '<a href="' . self::h($href) . '"' . ($active ? ' class="active" aria-current="page"' : '') . '>'
                 . self::h($label) . '</a>';
        };
        $groups = [];
        foreach ($items as $it) {
            $groups[$it['area'] ?? ''][] = $it;
        }
        if (isset($groups['account'])) {                       // My account at the end
            $account = $groups['account'];
            unset($groups['account']);
            $groups['account'] = $account;
        }
        echo '<aside class="sidebar"><a class="brand" href="' . self::href('/home.php') . '">MDMS-Cy'
           . '<span class="brand-sub">Meter Data Management</span></a>'
           . '<nav class="side-nav" aria-label="Main menu">' . $link(self::url('/home.php'), 'Home');
        foreach ($groups as $area => $list) {
            echo '<p class="nav-title">' . self::h(self::AREA_TITLES[$area] ?? ucfirst((string) $area)) . '</p>';
            foreach ($list as $it) {
                echo $link($it['href'], $it['label']);        // Menu already added the base
            }
        }
        $name = (string) Auth::name();
        $initials = '';
        foreach (array_slice(preg_split('/\s+/u', trim($name)) ?: [], 0, 2) as $word) {
            $initials .= function_exists('mb_substr') ? mb_substr($word, 0, 1) : substr($word, 0, 1);
        }
        $avatar = self::hasOwnPhoto()      // a technician's photo, served by account/photo.php (own photo only)
            ? '<img class="avatar photo" src="' . self::href('/account/photo.php') . '" alt="" width="40" height="40">'
            : '<span class="avatar" aria-hidden="true">' . self::h($initials) . '</span>';
        echo '</nav><form class="logout" method="post" action="' . self::href('/logout.php') . '">' . Csrf::field()
           . '<div class="user">' . $avatar
           . '<span class="who">' . self::h($name) . ' · ' . self::h(Auth::role()) . '</span></div>'
           . '<button type="submit">Log out</button></form></aside>';
    }

    /**
     * Whether the logged-in user is a technician whose photo file is on this server. Checked once per session (the
     * answer is kept in the session), so the side menu never shows a broken image and costs no query on every page.
     * Any problem means "no photo": the initials are shown instead.
     */
    private static function hasOwnPhoto(): bool
    {
        if (Auth::role() !== 'TECHNICIAN') {
            return false;
        }
        $user = Auth::userId();
        if (($_SESSION['own_photo']['user'] ?? null) !== $user) {
            try {
                $path = Db::row('sp_GetMyProfile')['photo_path'] ?? null;
                $ok = Upload::locate($path, 'technician-photos') !== null;
            } catch (\Throwable $e) {
                $ok = false;
            }
            $_SESSION['own_photo'] = ['user' => $user, 'ok' => $ok];
        }
        return (bool) $_SESSION['own_photo']['ok'];
    }

    public static function footer(): void
    {
        echo '</main><footer>EPL342 · Group 10 · MDMS-Cy</footer>' . (self::$shell ? '</div>' : '') . '</body></html>';
    }

    /** Shows an error message inside the page (after a failed procedure call). */
    public static function error(DbError $e): void
    {
        echo '<p class="flash error" role="alert">' . self::h($e->getUserMessage()) . '</p>';
    }

    /** Ends the request with an error page and an HTTP status. */
    public static function fail(int $status, string $title, string $message): void   // never returns (exit); PHP 8.0 has no "never"
    {
        if (!headers_sent()) {
            http_response_code($status);
        }
        self::header($title);
        echo '<p class="flash error" role="alert">' . self::h($message) . '</p>'
           . '<p><a href="' . self::href('/home.php') . '">Back to the home page</a></p>';
        self::footer();
        exit;
    }
}
