import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/models/product.dart';
import '../../inventory/services/inventory_service.dart';
import '../../purchases/services/purchase_workflow_service.dart';
import '../models/warehouse_models.dart';
import '../services/warehouse_service.dart';

part 'sections/warehouse_receiving.dart';
part 'sections/warehouse_management.dart';

const _warehouseGreen = Color(0xFF07835F);
const _warehouseInk = Color(0xFF17362D);
const _warehouseMuted = Color(0xFF61756C);
const _warehousePale = Color(0xFFE7F5EF);
