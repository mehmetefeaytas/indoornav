/// JSON veri setinden SQLite'a toplu içe aktarma.
library;

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import 'dataset_bundle.dart';

class ImportService {
  /// Tüm veri setini veritabanına aktarır (tek transaction).
  static Future<void> importAll(Database db, DatasetBundle bundle) async {
    await db.transaction((txn) async {
      // buildings
      final b = bundle.building;
      await txn.insert('buildings', {
        'building_id': b.buildingId,
        'external_id': b.name,
        'name': b.name,
        'address': b.address,
        'phone': b.phone,
        'email': b.email,
        'latitude': b.latitude,
        'longitude': b.longitude,
        'opening_hours': b.openingHours,
      });

      // floors + map_assets
      for (final f in bundle.floors) {
        await txn.insert('floors', {
          'floor_id': f.floorId,
          'building_id': f.buildingId,
          'level_no': f.levelNo,
          'name': f.name,
          'map_asset': f.mapAsset,
          'width': f.width,
          'height': f.height,
          'meters_per_unit': f.metersPerUnit,
        });
        await txn.insert('map_assets', {
          'asset_id': 'asset_${f.floorId}',
          'floor_id': f.floorId,
          'path': f.mapAsset,
          'width': f.width,
          'height': f.height,
        });
      }

      // nodes
      final nodeFloorId = <String, String>{};
      for (final f in bundle.floors) {
        for (final n in bundle.graphNodes.where((n) => n.floorNo == f.levelNo)) {
          nodeFloorId[n.nodeId] = f.floorId;
        }
      }
      final batch = txn.batch();
      for (final n in bundle.graphNodes) {
        batch.insert('nodes', {
          'node_id': n.nodeId,
          'building_id': bundle.building.buildingId,
          'floor_id': nodeFloorId[n.nodeId],
          'floor_no': n.floorNo,
          'node_type': n.nodeType.name.toUpperCase(),
          'name': n.name,
          'x': n.x,
          'y': n.y,
          'normalized_x': n.x / NavConstants.svgWidth,
          'normalized_y': n.y / NavConstants.svgHeight,
          'location_id': n.locationId,
          'door_node_id': n.doorNodeId,
          'verification_status': n.verificationStatus,
        });
      }
      await batch.commit(noResult: true);

      // edges
      final edgeBatch = txn.batch();
      for (final e in bundle.graphEdges) {
        edgeBatch.insert('edges', {
          'edge_id': e.edgeId,
          'source_node_id': e.sourceNodeId,
          'destination_node_id': e.destinationNodeId,
          'distance_meters': e.distanceMeters,
          'edge_type': e.edgeType.name.toUpperCase(),
          'is_bidirectional': e.isBidirectional ? 1 : 0,
          'is_accessible': e.isAccessible ? 1 : 0,
          'estimated_travel_time_sec': e.estimatedTravelTimeSec,
          'is_active': e.isActive ? 1 : 0,
          'verification_status': e.verificationStatus,
        });
      }
      await edgeBatch.commit(noResult: true);

      // places
      for (final pl in bundle.places) {
        await txn.insert('places', {
          'place_id': pl.placeId,
          'name': pl.name,
          'place_type': pl.placeType.name.toUpperCase(),
          'category_names': jsonEncode(pl.categoryNames),
          'floor_nos': jsonEncode(pl.floorNos),
          'location_ids': jsonEncode(pl.locationIds),
          'logo_url': pl.logoUrl,
          'slug': pl.placeId,
          'phone': pl.phone,
          'is_soon': 0,
        });
      }

      // qr_locations: her konum düğümü için QR kodu üret
      for (final n in bundle.graphNodes.where((n) => n.locationId != null)) {
        await txn.insert('qr_locations', {
          'node_id': n.nodeId,
          'code': QrFormat.encode(floorNo: n.floorNo, locationId: n.locationId!),
          'floor_id': nodeFloorId[n.nodeId],
        });
      }

      // entrances (giriş/çıkış noktaları — v2)
      for (final e in bundle.entrances) {
        await txn.insert('entrances', {
          'entrance_id': e.entranceId,
          'building_id': e.buildingId,
          'floor_no': e.floorNo,
          'floor_label': e.floorLabel,
          'name': e.name,
          'short_name': e.shortName,
          'x': e.x,
          'y': e.y,
          'node_id': e.nodeId,
          'verification_status': e.verificationStatus,
        });
      }

      // dataset_metadata
      for (final entry in bundle.metadata.entries) {
        await txn.insert('dataset_metadata', {
          'key': entry.key,
          'value': entry.value,
        });
      }
    });
  }
}
