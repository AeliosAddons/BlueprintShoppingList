import cairocffi as cairo, math
from PIL import Image
S=512
surf=cairo.ImageSurface(cairo.FORMAT_ARGB32,S,S); c=cairo.Context(surf)
def rr(x,y,w,h,r):
    c.new_sub_path(); c.arc(x+w-r,y+r,r,-math.pi/2,0); c.arc(x+w-r,y+h-r,r,0,math.pi/2)
    c.arc(x+r,y+h-r,r,math.pi/2,math.pi); c.arc(x+r,y+r,r,math.pi,1.5*math.pi); c.close_path()
# blueprint paper
g=cairo.LinearGradient(0,0,0,S); g.add_color_stop_rgb(0,0.16,0.42,0.78); g.add_color_stop_rgb(1,0.07,0.22,0.50)
rr(8,8,S-16,S-16,56); c.set_source(g); c.fill_preserve(); c.save(); c.clip()
c.set_source_rgba(1,1,1,0.12); c.set_line_width(3)
for i in range(0,S,48):
    c.move_to(i,0); c.line_to(i,S); c.move_to(0,i); c.line_to(S,i)
c.stroke(); c.restore()
rr(8,8,S-16,S-16,56); c.set_source_rgba(0.85,0.93,1,0.9); c.set_line_width(12); c.stroke()
# house outline
c.set_source_rgb(0.95,0.98,1); c.set_line_width(26); c.set_line_join(cairo.LINE_JOIN_ROUND); c.set_line_cap(cairo.LINE_CAP_ROUND)
c.move_to(96,250); c.line_to(236,120); c.line_to(376,250); c.stroke()
c.move_to(130,222); c.line_to(130,392); c.line_to(342,392); c.line_to(342,222); c.stroke()
rr(200,290,72,102,10); c.stroke()   # door
c.move_to(290,170); c.line_to(290,140); c.line_to(326,140); c.line_to(326,200); c.stroke()  # chimney
# gold check badge
cx,cy,r=372,380,98
c.arc(cx,cy,r+10,0,2*math.pi); c.set_source_rgb(0.25,0.14,0.03); c.fill()
gg=cairo.RadialGradient(cx-30,cy-30,10,cx,cy,r); gg.add_color_stop_rgb(0,1,0.88,0.45); gg.add_color_stop_rgb(1,0.85,0.55,0.08)
c.arc(cx,cy,r,0,2*math.pi); c.set_source(gg); c.fill()
c.set_source_rgb(0.22,0.12,0.02); c.set_line_width(30)
c.move_to(cx-48,cy+2); c.line_to(cx-12,cy+38); c.line_to(cx+50,cy-36); c.stroke()
surf.write_to_png('/tmp/icon/icon512.png')
im=Image.open('/tmp/icon/icon512.png').convert('RGBA')
im.resize((256,256),Image.LANCZOS).save('/home/claude/blueprintshoppinglist/Media/Icon.png')
small=im.resize((64,64),Image.LANCZOS)
small.save('/home/claude/blueprintshoppinglist/Media/Icon.tga')   # 32-bit uncompressed TGA
small.save('/tmp/icon/icon64.png')
print(Image.open('/home/claude/blueprintshoppinglist/Media/Icon.tga').info, Image.open('/home/claude/blueprintshoppinglist/Media/Icon.tga').mode)
