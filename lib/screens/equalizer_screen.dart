import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import '../providers/player_provider.dart';
import '../theme/app_theme.dart';

class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _initEnabled();
  }

  Future<void> _initEnabled() async {
    final eq = context.read<PlayerProvider>().equalizer;
    final on = eq.enabled;
    if (mounted) setState(() => _enabled = on);
  }

  @override
  Widget build(BuildContext context) {
    final eq = context.read<PlayerProvider>().equalizer;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Equalizer'),
        actions: [
          Switch(
            value: _enabled,
            activeThumbColor: AppColors.primary,
            onChanged: (v) async {
              await eq.setEnabled(v);
              setState(() => _enabled = v);
            },
          ),
        ],
      ),
      body: FutureBuilder<AndroidEqualizerParameters>(
        future: eq.parameters,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.equalizer, size: 60, color: AppColors.onSurface),
                    SizedBox(height: 16),
                    Text(
                      'Equalizer hanya tersedia di Android\nsaat lagu diputar',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.onSurface),
                    ),
                  ],
                ),
              ),
            );
          }
          final params = snapshot.data!;
          return Column(
            children: [
              const SizedBox(height: 12),
              Text(
                _enabled ? 'Equalizer Aktif' : 'Equalizer Nonaktif',
                style: TextStyle(
                  color: _enabled ? AppColors.primary : AppColors.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              // Sliders vertikal per band
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      for (final band in params.bands)
                        _BandSlider(
                          band: band,
                          min: params.minDecibels,
                          max: params.maxDecibels,
                          enabled: _enabled,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BandSlider extends StatefulWidget {
  final AndroidEqualizerBand band;
  final double min;
  final double max;
  final bool enabled;
  const _BandSlider({
    required this.band,
    required this.min,
    required this.max,
    required this.enabled,
  });

  @override
  State<_BandSlider> createState() => _BandSliderState();
}

class _BandSliderState extends State<_BandSlider> {
  late double _gain;

  @override
  void initState() {
    super.initState();
    _gain = widget.band.gain;
  }

  @override
  Widget build(BuildContext context) {
    final hz = widget.band.centerFrequency;
    final label = hz >= 1000
        ? '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)}k'
        : hz.toStringAsFixed(0);

    return Expanded(
      child: Column(
        children: [
          Text('${_gain.toStringAsFixed(0)}dB',
              style: TextStyle(
                  color: AppColors.onSurface, fontSize: 10)),
          Expanded(
            child: RotatedBox(
              quarterTurns: -1,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: widget.enabled
                      ? AppColors.primary
                      : AppColors.onSurface.withValues(alpha: 0.3),
                  inactiveTrackColor:
                      AppColors.onSurface.withValues(alpha: 0.2),
                  thumbColor:
                      widget.enabled ? AppColors.primary : AppColors.onSurface,
                ),
                child: Slider(
                  value: _gain.clamp(widget.min, widget.max),
                  min: widget.min,
                  max: widget.max,
                  onChanged: widget.enabled
                      ? (v) {
                          setState(() => _gain = v);
                          widget.band.setGain(v);
                        }
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text('${label}Hz',
              style: TextStyle(
                  color: AppColors.onBackground, fontSize: 10)),
        ],
      ),
    );
  }
}
