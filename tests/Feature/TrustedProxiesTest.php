<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Middleware\TrustProxies;
use Tests\TestCase;

/**
 * Behind a TLS-terminating reverse proxy the panel must build https URLs,
 * or the browser blocks Livewire's script and endpoint as mixed content and
 * the login button silently does nothing.
 */
class TrustedProxiesTest extends TestCase
{
    use RefreshDatabase;

    private const PROXY = '172.18.0.3';

    protected function tearDown(): void
    {
        TrustProxies::flushState();
        putenv('TRUSTED_PROXIES');
        unset($_ENV['TRUSTED_PROXIES'], $_SERVER['TRUSTED_PROXIES']);

        parent::tearDown();
    }

    private function bootWithTrustedProxies(?string $value): void
    {
        TrustProxies::flushState();
        if ($value === null) {
            putenv('TRUSTED_PROXIES');
            unset($_ENV['TRUSTED_PROXIES'], $_SERVER['TRUSTED_PROXIES']);
        } else {
            putenv("TRUSTED_PROXIES={$value}");
            $_ENV['TRUSTED_PROXIES'] = $_SERVER['TRUSTED_PROXIES'] = $value;
        }
        $this->refreshApplication();
        $this->setUpTraits();
    }

    private function loginPageThroughProxy(string $remoteAddr)
    {
        return $this->withServerVariables(['REMOTE_ADDR' => $remoteAddr])
            ->withHeaders([
                'X-Forwarded-Proto' => 'https',
                'X-Forwarded-Host' => 'localkit.example.com',
                'X-Forwarded-Port' => '443',
            ])
            ->get('/login');
    }

    public function test_urls_use_https_when_the_proxy_is_trusted(): void
    {
        $this->bootWithTrustedProxies('172.18.0.0/16');

        $this->loginPageThroughProxy(self::PROXY)
            ->assertOk()
            ->assertSee('https://localkit.example.com/', false)
            ->assertDontSee('http://localkit.example.com/', false);
    }

    public function test_forwarded_headers_are_ignored_from_an_untrusted_address(): void
    {
        $this->bootWithTrustedProxies('172.18.0.0/16');

        $this->loginPageThroughProxy('192.168.40.134')
            ->assertOk()
            ->assertDontSee('https://localkit.example.com/', false);
    }

    public function test_no_proxy_is_trusted_by_default(): void
    {
        $this->bootWithTrustedProxies(null);

        $this->loginPageThroughProxy(self::PROXY)
            ->assertOk()
            ->assertDontSee('https://localkit.example.com/', false);
    }
}
