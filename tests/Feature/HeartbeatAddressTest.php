<?php

namespace Tests\Feature;

use App\Models\Device;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * A device whose state reports carry no address of its own still needs one
 * for its camera stream and telnet: the heartbeat's source address is used
 * when nothing else is known.
 */
class HeartbeatAddressTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        // Saving a device publishes its state to the Home Assistant broker,
        // which is not part of what is under test here.
        config(['app.enable.homeassistant' => false]);
    }

    private function fountain(?string $address): Device
    {
        $device = Device::create([
            'serial_number' => '20260801W00001',
            'device_type' => 'w7h',
            'secret' => 'secret',
            'mqtt_subdomain' => 'localkit',
            'firmware' => '456',
            'mac' => 'aa:bb:cc:dd:ee:ff',
            'bt_mac' => 'aa:bb:cc:dd:ee:f0',
            'ap_mac' => 'aa:bb:cc:dd:ee:f1',
            'chip_id' => 'chip',
            'timezone' => -8,
            'locale' => 'America/Los_Angeles',
        ]);

        $device->configuration = ['states' => ['ipAddress' => $address]];
        $device->saveQuietly();

        return $device;
    }

    private function heartbeatFrom(Device $device, string $address)
    {
        return $this->withServerVariables(['REMOTE_ADDR' => $address])
            ->get('/6/poll/w7h/heartbeat', [
                'X-Device' => sprintf('id=%s&type=W7H', $device->petkit_id),
            ]);
    }

    private function storedAddress(Device $device): ?string
    {
        return $device->fresh()->configuration['states']['ipAddress'] ?? null;
    }

    public function test_an_empty_address_is_filled_from_the_heartbeat(): void
    {
        $device = $this->fountain('');

        $this->heartbeatFrom($device, '192.168.40.134')->assertOk();

        $this->assertSame('192.168.40.134', $this->storedAddress($device));
    }

    public function test_a_known_address_is_not_overwritten(): void
    {
        $device = $this->fountain('10.0.0.5');

        $this->heartbeatFrom($device, '192.168.40.134')->assertOk();

        $this->assertSame('10.0.0.5', $this->storedAddress($device));
    }

    public function test_other_configuration_is_kept(): void
    {
        $device = $this->fountain('');
        $configuration = $device->configuration;
        $configuration['settings'] = ['camera' => true];
        $device->configuration = $configuration;
        $device->saveQuietly();

        $this->heartbeatFrom($device, '192.168.40.134')->assertOk();

        $this->assertTrue($device->fresh()->configuration['settings']['camera']);
    }
}
