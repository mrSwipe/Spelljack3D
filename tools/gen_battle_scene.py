#!/usr/bin/env python3
# gen_battle_scene.py — генератор scenes/battle.tscn (стол, свет, камера, аватары, HUD).
# Запуск из корня проекта: python3 tools/gen_battle_scene.py
# Сцену можно править и в редакторе Godot; генератор нужен, чтобы быстро
# пересобрать её с другими размерами стола / положением камеры.
import math, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Камера: откуда и куда смотрит (метры), угол обзора
CAM_EYE = (0.0, 9.0, 4.3)
CAM_TARGET = (0.0, 0.0, -0.55)
CAM_FOV = 47.0

# Аватары над дальним краем стола: (x, z, поворот по Y в градусах)
AVATAR_Y = 0.1       # подъём подставки над уровнем сукна
AVATAR_SCALE = 0.8
HERO = (-2.3, -3.85, 15.0)
ENEMY = (2.3, -3.85, -15.0)


def norm(v):
    l = math.sqrt(sum(c * c for c in v))
    return tuple(c / l for c in v)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def look_at(eye, target):
    """Transform3D камеры (смотрит вдоль −Z) в формате .tscn: строки базиса + origin."""
    z = norm(tuple(e - t for e, t in zip(eye, target)))
    x = norm(cross((0, 1, 0), z))
    y = cross(z, x)
    rows = [(x[0], y[0], z[0]), (x[1], y[1], z[1]), (x[2], y[2], z[2])]
    vals = [c for r in rows for c in r] + list(eye)
    return "Transform3D(" + ", ".join("%.6g" % v for v in vals) + ")"


def rot_y(deg, pos, k=1.0):
    a = math.radians(deg)
    c, s = math.cos(a) * k, math.sin(a) * k
    rows = [(c, 0, s), (0, k, 0), (-s, 0, c)]
    vals = [v for r in rows for v in r] + list(pos)
    return "Transform3D(" + ", ".join("%.6g" % v for v in vals) + ")"


def tr(pos):
    return "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %g, %g, %g)" % pos


scene = f'''[gd_scene load_steps=20 format=3]

[ext_resource type="Script" path="res://scripts/scene/battle.gd" id="1_main"]
[ext_resource type="Script" path="res://scripts/scene/board.gd" id="2_board"]
[ext_resource type="Script" path="res://scripts/scene/hud.gd" id="3_hud"]
[ext_resource type="Script" path="res://scripts/scene/avatar.gd" id="4_avatar"]
[ext_resource type="Script" path="res://scripts/scene/shake_camera.gd" id="5_cam"]
[ext_resource type="Texture2D" path="res://assets/cards/table_top.png" id="6_felt"]

[sub_resource type="ProceduralSkyMaterial" id="Sky_mat"]
sky_top_color = Color(0.05, 0.06, 0.09, 1)
sky_horizon_color = Color(0.12, 0.11, 0.1, 1)
ground_bottom_color = Color(0.03, 0.03, 0.04, 1)
ground_horizon_color = Color(0.12, 0.11, 0.1, 1)

[sub_resource type="Sky" id="Sky_1"]
sky_material = SubResource("Sky_mat")

[sub_resource type="Environment" id="Env_1"]
background_mode = 2
sky = SubResource("Sky_1")
ambient_light_source = 3
ambient_light_color = Color(0.55, 0.52, 0.48, 1)
ambient_light_energy = 0.4
tonemap_mode = 2
glow_enabled = true
glow_intensity = 0.3
glow_bloom = 0.0

[sub_resource type="PlaneMesh" id="Felt_mesh"]
size = Vector2(11, 7)

[sub_resource type="StandardMaterial3D" id="Felt_mat"]
albedo_texture = ExtResource("6_felt")
roughness = 0.95
texture_filter = 5

[sub_resource type="BoxMesh" id="Base_mesh"]
size = Vector3(11.6, 0.4, 7.6)

[sub_resource type="StandardMaterial3D" id="Wood_mat"]
albedo_color = Color(0.32, 0.19, 0.1, 1)
roughness = 0.55
metallic = 0.05

[sub_resource type="BoxMesh" id="Rim_long"]
size = Vector3(11.6, 0.16, 0.3)

[sub_resource type="BoxMesh" id="Rim_short"]
size = Vector3(0.3, 0.16, 7.0)

[sub_resource type="PlaneMesh" id="Floor_mesh"]
size = Vector2(60, 60)

[sub_resource type="StandardMaterial3D" id="Floor_mat"]
albedo_color = Color(0.06, 0.05, 0.05, 1)
roughness = 1.0

[node name="Battle" type="Node3D"]
script = ExtResource("1_main")

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("Env_1")

[node name="Sun" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.866025, -0.40558, 0.29237, 0, 0.584958, 0.811064, -0.5, -0.702486, 0.506403, 0, 8, 0)
light_color = Color(1, 0.95, 0.88, 1)
light_energy = 0.55
shadow_enabled = true

[node name="Lamp" type="OmniLight3D" parent="."]
transform = {tr((0, 4.2, 0.4))}
light_color = Color(1, 0.86, 0.66, 1)
light_energy = 1.1
shadow_enabled = true
omni_range = 12.0
omni_attenuation = 1.4

[node name="Camera" type="Camera3D" parent="."]
transform = {look_at(CAM_EYE, CAM_TARGET)}
fov = {CAM_FOV}
current = true
script = ExtResource("5_cam")

[node name="Table" type="Node3D" parent="."]

[node name="Felt" type="MeshInstance3D" parent="Table"]
mesh = SubResource("Felt_mesh")
surface_material_override/0 = SubResource("Felt_mat")

[node name="Base" type="MeshInstance3D" parent="Table"]
transform = {tr((0, -0.205, 0))}
mesh = SubResource("Base_mesh")
surface_material_override/0 = SubResource("Wood_mat")

[node name="RimNear" type="MeshInstance3D" parent="Table"]
transform = {tr((0, 0.06, 3.65))}
mesh = SubResource("Rim_long")
surface_material_override/0 = SubResource("Wood_mat")

[node name="RimFar" type="MeshInstance3D" parent="Table"]
transform = {tr((0, 0.06, -3.65))}
mesh = SubResource("Rim_long")
surface_material_override/0 = SubResource("Wood_mat")

[node name="RimLeft" type="MeshInstance3D" parent="Table"]
transform = {tr((-5.65, 0.06, 0))}
mesh = SubResource("Rim_short")
surface_material_override/0 = SubResource("Wood_mat")

[node name="RimRight" type="MeshInstance3D" parent="Table"]
transform = {tr((5.65, 0.06, 0))}
mesh = SubResource("Rim_short")
surface_material_override/0 = SubResource("Wood_mat")

[node name="Floor" type="MeshInstance3D" parent="."]
transform = {tr((0, -3.0, 0))}
mesh = SubResource("Floor_mesh")
surface_material_override/0 = SubResource("Floor_mat")

[node name="Hero" type="Node3D" parent="."]
transform = {rot_y(HERO[2], (HERO[0], AVATAR_Y, HERO[1]), AVATAR_SCALE)}
script = ExtResource("4_avatar")
model = "knight"
title = "ГЕРОЙ"
color = Color(0.95, 0.82, 0.35, 1)

[node name="Enemy" type="Node3D" parent="."]
transform = {rot_y(ENEMY[2], (ENEMY[0], AVATAR_Y, ENEMY[1]), AVATAR_SCALE)}
script = ExtResource("4_avatar")
model = "goblin"
title = "ПРОТИВНИК"
color = Color(0.45, 0.7, 0.25, 1)

[node name="HUD" type="CanvasLayer" parent="."]
script = ExtResource("3_hud")

[node name="Board" type="Node3D" parent="."]
script = ExtResource("2_board")
hud_path = NodePath("../HUD")
camera_path = NodePath("../Camera")
hero_path = NodePath("../Hero")
enemy_path = NodePath("../Enemy")
'''
os.makedirs(os.path.join(ROOT, "scenes"), exist_ok=True)
with open(os.path.join(ROOT, "scenes", "battle.tscn"), "w", encoding="utf-8") as f:
    f.write(scene)
print("written scenes/battle.tscn")
