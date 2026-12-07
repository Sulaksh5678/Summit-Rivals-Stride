using Stride.Core.Mathematics;
using Stride.Engine;
using Stride.Graphics;
using Stride.Rendering;

internal static class TrackDecor
{
    // Batched geometry: a small number of materials/draw calls per 128m chunk.
    public static Model Build(Game game,Track terrain,MapSpec spec,int start,int end,int detail)
    {
        var trunks=new Batch(new Color(83,64,49),.10f);var leaves=new Batch(spec.Surface=="snow"?new Color(62,92,84):new Color(46,82,53),.15f);
        var buildings=new Batch(new Color(155,150,140),.32f);var roofs=new Batch(new Color(74,77,80),.33f);
        var random=new Random(spec.Id*1039+start*37);
        int step=detail>=3?5:detail>=1?8:14;
        for(int row=start;row<end;row+=step){
            var r=terrain.Rows[row];var c=(r[3]+r[4])*.5f;
            for(int side=0;side<2;side++){
                var a=r[side==0?1:6];var b=r[side==0?2:5];var p=Vector3.Lerp(a,b,(float)random.NextDouble());
                if(spec.Id is 1 or 3 or 4 or 5 or 6 or 8 or 9 && random.NextDouble()<.48){
                    float h=5+(float)random.NextDouble()*15;float w=3+(float)random.NextDouble()*3;
                    buildings.Box(p+Vector3.UnitY*h*.5f,new Vector3(w,h,w*.8f));
                    roofs.Box(p+Vector3.UnitY*(h+.12f),new Vector3(w+.35f,.24f,w*.8f+.35f));
                } else {
                    float h=5+(float)random.NextDouble()*7;
                    if(spec.Surface=="sand"){leaves.Cone(p,1.15f,h*.65f,6);}
                    else {trunks.Box(p+Vector3.UnitY*h*.32f,new Vector3(.30f,h*.64f,.30f));leaves.Cone(p+Vector3.UnitY*h*.22f,h*.23f,h*.78f,detail>=3?10:6);leaves.Cone(p+Vector3.UnitY*h*.48f,h*.17f,h*.55f,detail>=3?10:6);}
                }
            }
        }
        return OriginalAssets.Render(game,[trunks.Geometry(),leaves.Geometry(),buildings.Geometry(),roofs.Geometry()]);
    }
    private sealed class Batch(Color color,float gloss)
    {
        readonly List<VertexPositionNormalTexture> v=[];readonly List<int> i=[];
        void Quad(Vector3 a,Vector3 b,Vector3 c,Vector3 d,Vector3 n){int k=v.Count;foreach(var p in new[]{a,b,c,d})v.Add(new(p,n,Vector2.Zero));i.AddRange([k,k+2,k+1,k,k+3,k+2]);}
        public void Box(Vector3 p,Vector3 size){var e=size*.5f;var a=p-e;var b=p+e;
            Quad(new(a.X,a.Y,b.Z),new(b.X,a.Y,b.Z),new(b.X,b.Y,b.Z),new(a.X,b.Y,b.Z),Vector3.UnitZ);
            Quad(new(b.X,a.Y,a.Z),new(a.X,a.Y,a.Z),new(a.X,b.Y,a.Z),new(b.X,b.Y,a.Z),-Vector3.UnitZ);
            Quad(new(b.X,a.Y,b.Z),new(b.X,a.Y,a.Z),new(b.X,b.Y,a.Z),new(b.X,b.Y,b.Z),Vector3.UnitX);
            Quad(new(a.X,a.Y,a.Z),new(a.X,a.Y,b.Z),new(a.X,b.Y,b.Z),new(a.X,b.Y,a.Z),-Vector3.UnitX);
            Quad(new(a.X,b.Y,b.Z),new(b.X,b.Y,b.Z),new(b.X,b.Y,a.Z),new(a.X,b.Y,a.Z),Vector3.UnitY);
        }
        public void Cone(Vector3 p,float radius,float height,int sides){for(int j=0;j<sides;j++){float a=j*MathUtil.TwoPi/sides,b=(j+1)*MathUtil.TwoPi/sides;var x=p+new Vector3(MathF.Cos(a)*radius,0,MathF.Sin(a)*radius);var y=p+new Vector3(MathF.Cos(b)*radius,0,MathF.Sin(b)*radius);var top=p+Vector3.UnitY*height;var normal=Vector3.Cross(top-x,y-x);normal.Normalize();int n=v.Count;v.Add(new(x,normal,Vector2.Zero));v.Add(new(y,normal,Vector2.Zero));v.Add(new(top,normal,Vector2.Zero));i.AddRange([n,n+1,n+2]);}}
        public Geometry Geometry()=>new(v.ToArray(),i.ToArray(),color,0,gloss,TwoSided:true);
    }
}
