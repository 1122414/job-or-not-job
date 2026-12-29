"""Bake a continuous base-colour material onto the graduate's articulated head in Blender."""
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from anatomy import configure, head_mesh, portrait_chart, sculpt
from surface import DESIGN, OUT, mh, smooth


def bake(destination):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 2
    _,outer,_ = configure()
    raw,ids,tri,body_uv,atlas_uv = head_mesh(outer)
    assert atlas_uv.max()<1 and atlas_uv.min()>0
    geometry = bpy.data.meshes.new("Head")
    geometry.from_pydata(sculpt(raw)*.001,[],tri)
    obj = bpy.data.objects.new("Head",geometry)
    scene.collection.objects.link(obj)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    def uv_map(name,uv):
        channel = geometry.uv_layers.new(name=name)
        data = uv[tri.ravel()].copy()
        data[:,1] = 1-data[:,1]
        channel.data.foreach_set("uv",data.ravel().astype('f'))

    uv_map("hm08",body_uv)
    uv_map("Front",portrait_chart(raw)/1254.)
    uv_map("Output",atlas_uv)
    geometry.uv_layers.active_index = 2
    geometry.uv_layers[2].active_render = True
    # Blend in object space instead of letting a triangle interpolate from the
    # chin into a separate face chart. The ears and neck use the native UVs.
    x,y,z = raw.T
    temple = smooth(1580,1619,y)
    blend = smooth(72+temple*32,125+temple*4,z)*smooth(1478,1498,y)*smooth(1705,1678,y)
    attribute = geometry.attributes.new(name="Facial plane",type='FLOAT',domain='POINT')
    attribute.data.foreach_set('value',blend.astype('f'))
    material = bpy.data.materials.new("Skin bake")
    material.use_nodes = True
    obj.data.materials.append(material)
    links = material.node_tree.links
    nodes = material.node_tree.nodes
    nodes.clear()

    def texture(path,uv_name):
        chart = nodes.new("ShaderNodeUVMap")
        chart.uv_map = uv_name
        surface = nodes.new("ShaderNodeTexImage")
        surface.image = bpy.data.images.load(str(path))
        links.new(chart.outputs[0],surface.inputs[0])
        return surface.outputs[0]

    native = texture(mh.find('young_lightskinned_male_diffuse3.png'),"hm08")
    portrait = texture(DESIGN/"portrait.png","Front")
    tint = nodes.new("ShaderNodeMixRGB")
    tint.blend_type = 'MULTIPLY'
    tint.inputs[0].default_value = 1.
    tint.inputs[2].default_value = (.95,.946,.97,1.)
    links.new(native,tint.inputs[1])
    mask = nodes.new("ShaderNodeAttribute")
    mask.attribute_name = "Facial plane"
    mix = nodes.new("ShaderNodeMixRGB")
    links.new(mask.outputs["Fac"],mix.inputs[0])
    links.new(tint.outputs[0],mix.inputs[1])
    links.new(portrait,mix.inputs[2])
    diffuse = nodes.new("ShaderNodeEmission")
    links.new(mix.outputs[0],diffuse.inputs["Color"])
    links.new(diffuse.outputs[0],nodes.new("ShaderNodeOutputMaterial").inputs[0])
    target = nodes.new("ShaderNodeTexImage")
    tile = bpy.data.images.new("Skin",width=2048,height=2048,alpha=False)
    target.image = tile
    nodes.active = target
    bpy.ops.object.bake(type='EMIT',margin=14,margin_type='EXTEND',uv_layer="Output")
    destination.parent.mkdir(exist_ok=True,parents=True)
    tile.filepath_raw = str(destination)
    tile.file_format = "PNG"
    tile.save()
    print("Baked skin",destination)


if __name__=='__main__':
    bake(OUT/'skin.png')
