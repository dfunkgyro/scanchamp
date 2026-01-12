import 'dart:math' as math;
import 'package:flutter/material.dart';

enum ScanOverlayStyle {
  frame,
  crosshair,
  corners,
  dot,
  figmaPulse,
  figmaOrbit,
  figmaGrid,
  none,
}

class ScanOverlay extends StatefulWidget {
  final Color? frameColor;
  final Color? lineColor;
  final ScanOverlayStyle style;
  final bool isActive;

  const ScanOverlay({
    super.key,
    this.frameColor,
    this.lineColor,
    this.style = ScanOverlayStyle.frame,
    this.isActive = true,
  });

  @override
  State<ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<ScanOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;
  late final Animation<double> _scanAnimation;
  static const Duration _defaultDuration = Duration(milliseconds: 1600);

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: _defaultDuration,
    );
    _scanAnimation = CurvedAnimation(
      parent: _scanController,
      curve: Curves.easeInOutCubic,
    );
    if (widget.isActive) {
      _scanController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ScanOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextDuration = _animationDurationForStyle(widget.style);
    if (_scanController.duration != nextDuration) {
      _scanController.duration = nextDuration;
      if (widget.isActive) {
        _scanController
          ..reset()
          ..repeat();
      }
    }
    if (widget.isActive && !_scanController.isAnimating) {
      _scanController.repeat();
    } else if (!widget.isActive && _scanController.isAnimating) {
      _scanController.stop();
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  Duration _animationDurationForStyle(ScanOverlayStyle style) {
    switch (style) {
      case ScanOverlayStyle.figmaPulse:
        return const Duration(milliseconds: 1400);
      case ScanOverlayStyle.figmaOrbit:
        return const Duration(milliseconds: 1800);
      case ScanOverlayStyle.figmaGrid:
        return const Duration(milliseconds: 1500);
      default:
        return _defaultDuration;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Top overlay
        Container(
          color: Colors.black.withOpacity(0.45),
          height: MediaQuery.of(context).size.height * 0.3,
        ),

        // Middle section with transparent scan area
        Center(
          child: AnimatedBuilder(
            animation: _scanAnimation,
            builder: (context, child) {
              final borderColor = widget.frameColor ?? Colors.white;
              final borderWidth = widget.style == ScanOverlayStyle.none ? 0.0 : 2.0;
              return Container(
                width: MediaQuery.of(context).size.width * 0.7,
                height: MediaQuery.of(context).size.width * 0.7,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: borderColor,
                    width: borderWidth,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: CustomPaint(
                  painter: ScanOverlayPainter(
                    frameColor: widget.frameColor ?? Colors.white,
                    lineColor: widget.lineColor ?? Colors.greenAccent,
                    style: widget.style,
                    isActive: widget.isActive,
                    scanProgress: _scanAnimation.value,
                  ),
                ),
              );
            },
          ),
        ),

        // Bottom overlay
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            color: Colors.black.withOpacity(0.45),
            height: MediaQuery.of(context).size.height * 0.3,
          ),
        ),

        // Left overlay
        Positioned(
          top: MediaQuery.of(context).size.height * 0.3,
          bottom: MediaQuery.of(context).size.height * 0.3,
          left: 0,
          child: Container(
            color: Colors.black.withOpacity(0.45),
            width: (MediaQuery.of(context).size.width -
                    MediaQuery.of(context).size.width * 0.7) /
                2,
          ),
        ),

        // Right overlay
        Positioned(
          top: MediaQuery.of(context).size.height * 0.3,
          bottom: MediaQuery.of(context).size.height * 0.3,
          right: 0,
          child: Container(
            color: Colors.black.withOpacity(0.45),
            width: (MediaQuery.of(context).size.width -
                    MediaQuery.of(context).size.width * 0.7) /
                2,
          ),
        ),

        // Instructions
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.2,
          left: 0,
          right: 0,
          child: Column(
            children: [
              if (widget.style != ScanOverlayStyle.none)
                Icon(
                  Icons.qr_code_scanner,
                  color: widget.frameColor ?? Colors.white,
                  size: 48,
                ),
              SizedBox(height: 16),
              Text(
                'Position QR/Barcode within the frame',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: 8),
              Text(
                widget.isActive
                    ? 'Scanning enabled'
                    : 'Idle mode: tap a mode to scan',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ScanOverlayPainter extends CustomPainter {
  final Color frameColor;
  final Color lineColor;
  final ScanOverlayStyle style;
  final bool isActive;
  final double scanProgress;

  ScanOverlayPainter({
    required this.frameColor,
    required this.lineColor,
    required this.style,
    required this.isActive,
    required this.scanProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = frameColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    switch (style) {
      case ScanOverlayStyle.frame:
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width, size.height),
          paint,
        );
        break;
      case ScanOverlayStyle.crosshair:
        canvas.drawLine(
          Offset(size.width / 2, 0),
          Offset(size.width / 2, size.height),
          paint,
        );
        canvas.drawLine(
          Offset(0, size.height / 2),
          Offset(size.width, size.height / 2),
          paint,
        );
        break;
      case ScanOverlayStyle.corners:
        final path = Path();
        const cornerLength = 20.0;

        path.moveTo(0, cornerLength);
        path.lineTo(0, 0);
        path.lineTo(cornerLength, 0);

        path.moveTo(size.width - cornerLength, 0);
        path.lineTo(size.width, 0);
        path.lineTo(size.width, cornerLength);

        path.moveTo(size.width, size.height - cornerLength);
        path.lineTo(size.width, size.height);
        path.lineTo(size.width - cornerLength, size.height);

        path.moveTo(cornerLength, size.height);
        path.lineTo(0, size.height);
        path.lineTo(0, size.height - cornerLength);

        canvas.drawPath(path, paint);
        break;
      case ScanOverlayStyle.dot:
        canvas.drawCircle(
          Offset(size.width / 2, size.height / 2),
          8,
          paint..style = PaintingStyle.fill,
        );
        break;
      case ScanOverlayStyle.figmaPulse:
        _drawFigmaPulse(canvas, size);
        break;
      case ScanOverlayStyle.figmaOrbit:
        _drawFigmaOrbit(canvas, size);
        break;
      case ScanOverlayStyle.figmaGrid:
        _drawFigmaGrid(canvas, size);
        break;
      case ScanOverlayStyle.none:
        break;
    }

    if (isActive && style != ScanOverlayStyle.none) {
      final scanningPaint = Paint()
        ..color = lineColor.withOpacity(0.8)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final scanningPath = Path();
      final scanningOffset = scanProgress * size.height;

      scanningPath.moveTo(8, scanningOffset % size.height);
      scanningPath.lineTo(size.width - 8, scanningOffset % size.height);

      canvas.drawPath(scanningPath, scanningPaint);
    }
  }

  void _drawFigmaPulse(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.35;
    final pulseRadius = baseRadius + (scanProgress * 12);
    final pulsePaint = Paint()
      ..color = lineColor.withOpacity(0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final innerPaint = Paint()
      ..color = frameColor.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final glowPaint = _glowPaint(lineColor.withOpacity(0.6), 8);
    canvas.drawCircle(center, baseRadius, innerPaint);
    canvas.drawCircle(center, baseRadius, glowPaint);
    canvas.drawCircle(center, pulseRadius, pulsePaint);
  }

  void _drawFigmaOrbit(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.32;
    final orbitPaint = Paint()
      ..color = frameColor.withOpacity(0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final orbitGlow = _glowPaint(frameColor.withOpacity(0.4), 6);
    canvas.drawCircle(center, radius, orbitPaint);
    canvas.drawCircle(center, radius, orbitGlow);
    final dotAngle = scanProgress * 6.28318;
    final dot = Offset(
      center.dx + radius * 0.85 * math.cos(dotAngle),
      center.dy + radius * 0.85 * math.sin(dotAngle),
    );
    final dotPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;
    final dotGlow = _glowPaint(lineColor.withOpacity(0.7), 8);
    canvas.drawCircle(dot, 7, dotGlow);
    canvas.drawCircle(dot, 5, dotPaint);
  }

  void _drawFigmaGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = frameColor.withOpacity(0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final step = size.width / 4;
    for (var i = 1; i < 4; i++) {
      final offset = step * i;
      canvas.drawLine(Offset(offset, 0), Offset(offset, size.height), gridPaint);
      canvas.drawLine(Offset(0, offset), Offset(size.width, offset), gridPaint);
    }
    final scanPaint = Paint()
      ..color = lineColor.withOpacity(0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final glowPaint = _glowPaint(lineColor.withOpacity(0.5), 8);
    final y = scanProgress * size.height;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), glowPaint);
    canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
  }

  Paint _glowPaint(Color color, double radius) {
    return Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius);
  }

  @override
  bool shouldRepaint(covariant ScanOverlayPainter oldDelegate) {
    return frameColor != oldDelegate.frameColor ||
        lineColor != oldDelegate.lineColor ||
        style != oldDelegate.style ||
        isActive != oldDelegate.isActive ||
        scanProgress != oldDelegate.scanProgress;
  }
}
