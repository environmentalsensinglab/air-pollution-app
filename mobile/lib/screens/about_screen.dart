/// About Screen - App information and credits

import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('About'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  Icon(Icons.air, size: 64, color: Colors.blue),
                  const SizedBox(height: 16),
                  Text(
                    'Air Quality Monitor',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('v1.0.0', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: 32),
            // About
            Text(
              'About',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              'This app displays real-time air quality data from PurpleAir sensors. It shows PM2.5 levels, AQI values, and other environmental metrics for monitoring air quality in your area.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            // Features
            Text(
              'Features',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildFeatureItem(
              '🗺️ Location Search',
              'Search by city or address name',
            ),
            _buildFeatureItem(
              '📊 Real-time Data',
              'Live updates every 5 minutes',
            ),
            _buildFeatureItem(
              '🎨 AQI Color Coding',
              'Easy visual air quality assessment',
            ),
            _buildFeatureItem(
              '📍 Sensor Locations',
              'Map view of nearby sensors',
            ),
            _buildFeatureItem('📈 Historical Data', 'Track air quality trends'),
            const SizedBox(height: 24),
            // Data Source
            Text(
              'Data Source',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Powered by PurpleAir',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Real-time air quality data collected from a global network of PurpleAir sensors.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // AQI Information
            Text(
              'AQI Scale',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildAqiIndicator(
              '🟢 Good',
              '0-50',
              'Air quality is satisfactory',
            ),
            _buildAqiIndicator(
              '🟡 Moderate',
              '51-100',
              'Air quality is acceptable',
            ),
            _buildAqiIndicator(
              '🟠 Unhealthy for Sensitive Groups',
              '101-150',
              'Members of sensitive groups may experience health effects',
            ),
            _buildAqiIndicator(
              '🔴 Unhealthy',
              '151-200',
              'Everyone may begin to experience health effects',
            ),
            _buildAqiIndicator(
              '🟣 Very Unhealthy',
              '201-300',
              'Health warning of emergency conditions',
            ),
            _buildAqiIndicator(
              '⚫ Hazardous',
              '301+',
              'Health alert: The entire population is more likely to be affected',
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureItem(String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildAqiIndicator(String level, String range, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(level, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Text(
                range,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
