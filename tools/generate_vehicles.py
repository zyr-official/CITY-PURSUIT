#!/usr/bin/env python3
"""Build five original, mobile-friendly stylized vehicle GLBs for CITY PURSUIT.
All geometry is generated locally; no external model or texture downloads are needed.
"""
import math
from pathlib import Path
import trimesh
from trimesh.visual.material import PBRMaterial
from trimesh.transformations import rotation_matrix

OUT = Path("assets/cars")
OUT.mkdir(parents=True, exist_ok=True)

def material(rgb, metallic=0.0, roughness=0.5):
    return PBRMaterial(name="vehicle_material",
        baseColorFactor=[rgb[0]/255, rgb[1]/255, rgb[2]/255, 1.0],
        metallicFactor=metallic, roughnessFactor=roughness)

def painted(mesh, mat):
    mesh.visual = trimesh.visual.TextureVisuals(material=mat)
    return mesh

def block(size, pos, mat):
    mesh = trimesh.creation.box(extents=size)
    mesh.apply_translation(pos)
    return painted(mesh, mat)

def wheel_mesh(radius, depth, pos, mat, sections=24):
    mesh = trimesh.creation.cylinder(radius=radius, height=depth, sections=sections)
    mesh.apply_transform(rotation_matrix(math.pi/2, [0, 1, 0]))
    mesh.apply_translation(pos)
    return painted(mesh, mat)

def sculpted_shell(length, width, mat):
    stations = [(-length*.50,width*.72),(-length*.39,width*.96),
        (-length*.18,width),(length*.20,width),(length*.40,width*.94),
        (length*.50,width*.78)]
    verts, faces = [], []
    for z, w in stations:
        c = w*.13
        verts.extend([[-w/2+c,.70,z],[w/2-c,.70,z],[w/2,.86,z],
            [w/2-c,.99,z],[-w/2+c,.99,z],[-w/2,.86,z]])
    for i in range(len(stations)-1):
        for j in range(6):
            a=i*6+j; b=i*6+(j+1)%6; c=(i+1)*6+(j+1)%6; d=(i+1)*6+j
            faces.extend([[a,b,c],[a,c,d]])
    faces.extend([[0,1,2],[0,2,3],[0,3,4],[0,4,5]])
    k=(len(stations)-1)*6
    faces.extend([[k+5,k+4,k+3],[k+5,k+3,k+2],[k+5,k+2,k+1],[k+5,k+1,k]])
    return painted(trimesh.Trimesh(vertices=verts, faces=faces, process=True), mat)

def quad_surface(points, mat):
    """Create a thin, sloped automotive glass/body panel from a four-corner quad."""
    verts = [list(p) for p in points]
    mesh = trimesh.Trimesh(vertices=verts, faces=[[0,1,2],[0,2,3]], process=True)
    return painted(mesh, mat)

def cabin_shell(width, cab_len, cab_h, body_mat):
    # A tapered fastback cabin: narrower roof, sloped A/C pillars and a lower beltline.
    half = width * .355
    zf, zr = -cab_len * .49, cab_len * .48
    verts = [
        [-half,1.00,zf-.12], [half,1.00,zf-.12],
        [half*.82,cab_h,zf*.56], [-half*.82,cab_h,zf*.56],
        [-half,1.00,zr+.10], [half,1.00,zr+.10],
        [half*.82,cab_h,zr*.72], [-half*.82,cab_h,zr*.72],
    ]
    quads = [
        [0,1,2,3], [4,7,6,5], [0,3,7,4], [1,5,6,2],
        [3,2,6,7], [0,4,5,1]
    ]
    faces = []
    for q in quads:
        faces.extend([[q[0],q[1],q[2]],[q[0],q[2],q[3]]])
    mesh = trimesh.Trimesh(vertices=verts, faces=faces, process=True)
    return painted(mesh, body_mat)

def build(filename, kind, color, accent, length, width):
    scene = trimesh.Scene()
    body = material(color,.32,.30); trim = material([25,30,38],.18,.43)
    glass = material([28,72,95],.58,.18); rubber = material([17,19,23],0,.92)
    alloy = material([178,188,198],.82,.22); lamp = material([255,244,194],.12,.2)
    red = material([220,34,30],.12,.24); detail = material(accent,.35,.27)
    blue = material([25,105,255],.15,.22)
    def add(name, mesh):
        scene.add_geometry(mesh, geom_name=name, node_name=name)
    # Continuous sculpted lower body, separate hood/deck and cabin surfaces.
    add("Chassis", block([width*.92,.28,length*.84],[0,.66,0],trim))
    add("SculptedBody", sculpted_shell(length,width,body))
    add("Hood", block([width*.76,.055,length*.30],[0,1.045,-length*.29],body))
    add("RearDeck", block([width*.76,.06,length*.20],[0,1.04,length*.36],body))
    cab_len = 1.75 if kind not in ("pickup","suv") else 1.95
    cab_h = 1.66 if kind not in ("pickup","suv") else 1.88
    add("CabinShell",cabin_shell(width,cab_len,cab_h,body))
    # Slanted front/rear glazing and tapered side glass follow the cabin silhouette.
    half = width * .355
    roof_half = half * .82
    front_low = -cab_len*.49-.105
    front_high = -cab_len*.49*.56
    rear_low = cab_len*.48+.085
    rear_high = cab_len*.48*.72
    add("Windshield",quad_surface([
        [-half*.94,1.045,front_low], [half*.94,1.045,front_low],
        [roof_half*.96,cab_h-.035,front_high],[-roof_half*.96,cab_h-.035,front_high]],glass))
    add("RearGlass",quad_surface([
        [-half*.94,1.045,rear_low],[half*.94,1.045,rear_low],
        [roof_half*.96,cab_h-.035,rear_high],[-roof_half*.96,cab_h-.035,rear_high]],glass))
    for side in (-1,1):
        x0=side*half*1.012; x1=side*roof_half*1.012
        add("SideWindow_%s"%side,quad_surface([
            [x0,1.075,front_low+.12],[x0,1.075,rear_low-.12],
            [x1,cab_h-.12,rear_high-.12],[x1,cab_h-.12,front_high+.12]],glass))
        add("WindowPillar_%s"%side,block([.065,.10,.12],[side*width*.36,1.48,-.02],trim))
        add("Mirror_%s"%side,block([.16,.09,.22],[side*width*.52,1.35,-.67],body))
        add("SideSkirt_%s"%side,block([.10,.17,length*.48],[side*width*.48,.66,0],trim))
        for axle,z in (("F",-length*.30),("R",length*.30)):
            add("Fender_%s_%s"%(axle,side),wheel_mesh(.53,.07,[side*width*.49,.78,z],trim,28))
    # Four named wheel meshes are separate scene nodes for Godot's wheel animation.
    for axle,z in (("F",-length*.30),("R",length*.30)):
        for side,s in (("L",-1),("R",1)):
            x=s*width*.51
            add("Wheel_%s%s"%(axle,side),wheel_mesh(.43,.28,[x,.61,z],rubber,28))
            add("Rim_%s%s"%(axle,side),wheel_mesh(.255,.292,[x,.61,z],alloy,20))
            add("Hub_%s%s"%(axle,side),wheel_mesh(.105,.30,[x,.61,z],trim,16))
    add("FrontBumper",block([width*.98,.22,.20],[0,.64,-length*.49],trim))
    add("RearBumper",block([width*.98,.20,.18],[0,.64,length*.49],trim))
    add("FrontGrille",block([.62,.20,.035],[0,.84,-length*.505],trim))
    for side in (-1,1):
        add("Headlight_%s"%side,block([.34,.12,.045],[side*.60,.91,-length*.505],lamp))
        add("TailLight_%s"%side,block([.30,.12,.05],[side*.62,.91,length*.505],red))
        add("DoorHandle_%s"%side,block([.06,.045,.18],[side*width*.505,1.02,.16],alloy))
        add("Exhaust_%s"%side,wheel_mesh(.075,.20,[side*.50,.52,length*.51],alloy,12))
    if kind in ("sport","race","muscle"):
        add("HoodStripe",block([.13,.025,length*.32],[0,1.085,-length*.29],detail))
        add("RoofStripe",block([.13,.025,cab_len*.58],[0,cab_h+.075,0],detail))
        add("FrontSplitter",block([width*1.03,.07,.24],[0,.49,-length*.50],detail))
        add("RearWing",block([width*.92,.09,.18],[0,1.25,length*.49],detail))
        for side in (-1,1):
            add("WingSupport_%s"%side,block([.07,.34,.08],[side*.48,1.10,length*.47],trim))
    if kind == "muscle":
        add("HoodScoop",block([.48,.16,.68],[0,1.18,-length*.30],trim))
    if kind == "pickup":
        add("CargoBed",block([width*.72,.16,length*.28],[0,1.04,length*.34],trim))
        for side in (-1,1):
            add("BedRail_%s"%side,block([.07,.30,length*.32],[side*width*.38,1.23,length*.34],body))
        add("BullBar",block([width*1.03,.32,.11],[0,.78,-length*.51],alloy))
    if kind == "interceptor":
        add("LightbarBase",block([width*.58,.07,.20],[0,cab_h+.12,-.02],trim))
        add("LightbarRed",block([.28,.08,.14],[-.20,cab_h+.19,-.02],red))
        add("LightbarBlue",block([.28,.08,.14],[.20,cab_h+.19,-.02],blue))
    add("RoofAntenna",block([.035,.18,.035],[.32,cab_h+.12,.40],trim))
    scene.export(OUT/filename, file_type="glb")

VEHICLES = [
    ("apex_gt_r.glb","sport",[220,54,45],[245,220,190],4.45,1.92),
    ("vortex_x.glb","race",[32,100,170],[255,205,55],4.50,2.02),
    ("ironclad_v8.glb","muscle",[65,72,82],[220,65,45],4.65,1.98),
    ("trailhawk_4x4.glb","pickup",[75,125,75],[225,190,90],4.80,2.02),
    ("night_runner.glb","interceptor",[28,38,56],[20,205,220],4.55,1.96),
]
for spec in VEHICLES:
    build(*spec)
    path=OUT/spec[0]
    print(f"Generated {path} ({path.stat().st_size} bytes)")
