import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../ha_panel.dart';

/// Vaillant boiler (eBUSd BAI + regulator 700): temps, pump, CWU, counters.
class BoilerPage extends StatelessWidget {
  final HaReader? ha;

  const BoilerPage({super.key, required this.ha});

  @override
  Widget build(BuildContext context) => haLoadingOr(ha, (reader) => _BoilerBody(ha: reader));
}

class _BoilerBody extends StatelessWidget {
  final HaReader ha;
  const _BoilerBody({required this.ha});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final boiler = ha.num('sensor.ebusd_bai_status01_temp_4', digits: 1);
    final flow = ha.num('sensor.ebusd_bai_flowtemp_temp', digits: 1);
    final flowDesired = ha.num('sensor.ebusd_bai_flowtempdesired', digits: 1);
    final ret = ha.num('sensor.ebusd_bai_returntemp_temp', digits: 1);
    final outdoor = ha.num('sensor.ebusd_bai_status01_temp_2', digits: 1);
    final outdoorAlt = ha.num('sensor.ebusd_700_displayedoutsidetemp', digits: 1);
    final pump = ha.text('sensor.ebusd_bai_status01_pumpstate');
    final circPump = ha.text('sensor.ebusd_bai_statuscirpump');
    final hcMode = ha.text('sensor.ebusd_bai_setmode_hcmode');
    final hwcMode = ha.text('sensor.ebusd_bai_status02_hwcmode');
    final hwcDesired = ha.num('sensor.ebusd_bai_status02_temp', digits: 0);
    final hwcTank = ha.num('sensor.ebusd_700_hwcstoragetemp', digits: 0);
    final storageDesired = ha.num('sensor.ebusd_bai_storagetempdesired', digits: 0);
    final storage = ha.num('sensor.ebusd_bai_storagetemp_temp', digits: 1);
    final hc1Flow = ha.num('sensor.ebusd_700_hc1flowtemp', digits: 1);
    final hc1Desired = ha.num('sensor.ebusd_700_hc1actualflowtempdesired', digits: 1);
    final hc1Pump = ha.text('sensor.ebusd_700_hc1pumpstatus');
    final hcHours = ha.num('sensor.ebusd_bai_hchours', digits: 0);
    final hwcHours = ha.num('sensor.ebusd_bai_hwchours', digits: 0);
    final pumpHours = ha.num('sensor.ebusd_bai_pumphours', digits: 0);
    final fanHours = ha.num('sensor.ebusd_bai_fanhours', digits: 0);
    final limiter = ha.text('sensor.ebusd_bai_templimiter');
    final ebusOk = ha.on('binary_sensor.ebusd_global_signal') || ha.on('binary_sensor.eas_ebusd_connected');

    final pumpOn = pump.toLowerCase() == 'on';
    final circOn = circPump.toLowerCase() == 'on';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.local_fire_department,
                label: tr('Temp. kotła'),
                value: boiler,
                unit: '°C',
                sub: 'BAI status01',
                color: k.accent,
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.arrow_upward,
                label: tr('Zasilanie'),
                value: flow,
                unit: '°C',
                sub: tr('zadane {flowDesired} °C', {'flowDesired': flowDesired}),
              ),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(icon: Icons.arrow_downward, label: tr('Powrót'), value: ret, unit: '°C'),
            ),
            const SizedBox(width: KTv.gap),
            Expanded(
              child: TvKpi(
                icon: Icons.water_drop,
                label: tr('CWU zasobnik'),
                value: hwcTank,
                unit: '°C',
                sub: tr('zadane {hwcDesired} °C', {'hwcDesired': hwcDesired}),
              ),
            ),
          ],
        ),
        const SizedBox(height: KTv.section),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 2,
                child: TvCard(
                  title: tr('Piec Vaillant'),
                  aside: ebusOk ? 'eBUS OK' : 'eBUS?',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          TvStatusChip(icon: Icons.settings, label: tr('Tryb CO'), value: hcMode),
                          TvStatusChip(icon: Icons.hot_tub, label: tr('Tryb CWU'), value: hwcMode),
                          TvStatusChip(
                            icon: Icons.loop,
                            label: tr('Pompa kotła'),
                            value: pumpOn ? tr('Wł') : tr('Wył'),
                            color: pumpOn ? k.ok : k.secondaryLabel,
                          ),
                          TvStatusChip(
                            icon: Icons.sync,
                            label: tr('Pompa obiegowa'),
                            value: circOn ? tr('Wł') : tr('Wył'),
                            color: circOn ? k.ok : k.secondaryLabel,
                          ),
                          TvStatusChip(
                            icon: Icons.thermostat,
                            label: tr('Zewnętrzna'),
                            value: '${outdoor == '—' ? outdoorAlt : outdoor} °C',
                          ),
                          TvStatusChip(
                            icon: Icons.warning_amber,
                            label: 'Limiter',
                            value: limiter,
                            color: limiter.toLowerCase() == 'on' ? k.warning : k.secondaryLabel,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _metric(context, tr('Zasobnik temp.'), storage, '°C'),
                      const SizedBox(height: 12),
                      _metric(context, tr('Zasobnik zadany'), storageDesired, '°C'),
                      const Spacer(),
                      Text('Vaillant · eBUSd BAI', style: context.text.labelSmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Obieg 1 (700)'),
                  aside: hc1Pump == '1' ? tr('pompa wł') : tr('pompa wył'),
                  child: Column(
                    children: [
                      _metric(context, tr('Zasilanie'), hc1Flow, '°C'),
                      const SizedBox(height: 12),
                      _metric(context, tr('Zadane'), hc1Desired, '°C'),
                      const SizedBox(height: 12),
                      _metric(
                        context,
                        tr('Pompa'),
                        hc1Pump == '1'
                            ? tr('Wł')
                            : hc1Pump == '0'
                            ? tr('Wył')
                            : hc1Pump,
                        null,
                      ),
                      const Spacer(),
                      Text(tr('Regulator 700'), style: context.text.labelSmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Liczniki'),
                  aside: 'godziny',
                  child: Column(
                    children: [
                      _metric(context, 'CO', hcHours, 'h'),
                      const SizedBox(height: 12),
                      _metric(context, tr('CWU'), hwcHours, 'h'),
                      const SizedBox(height: 12),
                      _metric(context, tr('Pompa'), pumpHours, 'h'),
                      const SizedBox(height: 12),
                      _metric(context, tr('Wentylator'), fanHours, 'h'),
                      const Spacer(),
                      Text('BAI counters', style: context.text.labelSmall),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _metric(BuildContext context, String label, String value, String? unit) {
    final t = context.text;
    final k = context.k;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: k.cardElevated,
        borderRadius: BorderRadius.circular(KTv.radiusSm),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: t.titleMedium?.copyWith(color: k.secondaryLabel)),
          ),
          TvValue(value, unit: unit, style: t.headlineSmall),
        ],
      ),
    );
  }
}
