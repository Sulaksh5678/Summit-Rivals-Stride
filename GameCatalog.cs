using System.Text.Json;
using Stride.Core.Mathematics;

internal sealed record CarSpec(int Id, string Name, string Brand, float Acceleration, float TopSpeed, float Grip, float Radius, string Paint, float HalfWidth, float HalfLength, float[][] Wheels, bool Available);
internal sealed record MapSpec(int Id, string Name, string Theme, float Length, float Width, float Grip, bool Loop, bool Imported, string Sky, string Horizon, string Surface);
internal sealed record Catalog(CarSpec[] Cars, MapSpec[] Maps)
{
    public static Catalog Load(string root) => JsonSerializer.Deserialize<Catalog>(File.ReadAllText(Path.Combine(root,"catalog.json"))) ?? throw new InvalidDataException("catalog");
}
internal sealed record Quality(string Name, int Width, int Height, bool SmallTextures, bool ReducedCars, bool Shadows, int AA, float FarClip, int SceneryRange)
{
    public static readonly Quality[] All = [
        new("Low", 960,540,true,true,false,0,280,200),
        new("Medium",1280,720,true,true,true,0,450,320),
        new("High",1920,1080,false,false,true,2,650,500),
        new("Ultra",2560,1440,false,false,true,4,1000,780),
        new("Extreme",3840,2160,false,false,true,4,1600,1200)];
}
internal sealed class RaceOptions
{
    public int Car=6, Map=14, Quality=2, Fps=120, Opponents=3, Laps=2, Width=0, Height=0;
    public bool Vsync=false;
    public static RaceOptions Parse(string[] args)
    {
        var x=new RaceOptions();
        for(int i=0;i<args.Length;i++) {
            if(args[i]=="--vsync") {x.Vsync=true;continue;}
            if(i+1>=args.Length || !int.TryParse(args[i+1],out int v))continue;
            switch(args[i]) {case "--car":x.Car=v;break;case "--map":x.Map=v;break;case "--quality":x.Quality=Math.Clamp(v,0,4);break;case "--fps":x.Fps=v;break;case "--opponents":x.Opponents=Math.Clamp(v,0,3);break;case "--laps":x.Laps=Math.Clamp(v,1,10);break;case "--width":x.Width=Math.Clamp(v,640,7680);break;case "--height":x.Height=Math.Clamp(v,360,4320);break;default:continue;} i++;
        }
        if(x.Fps!=0 && (x.Fps<30||x.Fps>360))x.Fps=120;
        return x;
    }
}
internal static class CourseMath
{
    public static Vector3 Center(this Track t,int i) => t.Rows[Math.Clamp(i,0,t.Rows.Length-1)][t.Rows[0].Length/2];
    public static int Index(this Track t,float s) => Math.Clamp((int)MathF.Round((s-t.Start)*.5f),0,t.Rows.Length-1);
    public static Vector3 Along(this Track t,int i) {
        var f=t.Center(i+1)-t.Center(i-1);f.Y=0; if(f.LengthSquared()<1e-8f)return -Vector3.UnitZ; f.Normalize();return f;
    }
    public static Vector3 Across(this Track t,int i) {var f=t.Along(i);return new Vector3(-f.Z,0,f.X);}
    public static Vector3 Point(this Track t,int i,float lane) {var r=t.Rows[Math.Clamp(i,0,t.Rows.Length-1)];var c=r[r.Length/2];var a=t.Across(i);var target=c+a*lane; // interpolate bank from corresponding road edges
        var edge=lane>=0?r[^1]:r[0];var d=Vector3.Dot(edge-c,a);if(MathF.Abs(d)>.01f)target.Y=c.Y+(edge.Y-c.Y)*lane/d;return target;}
    public static float Heading(this Track t,int i) {var f=t.Along(i);return MathF.Atan2(-f.X,-f.Z);}
    public static int Nearest(this Track t,Vector3 p,int near,int range=16) {
        int last=t.Rows.Length-1,best=Math.Clamp(near,0,last);float d=float.MaxValue;
        for(int j=-range;j<=range;j++) {int k=near+j;if(t.Loop>0)k=(k%last+last)%last;else if(k<0||k>last)continue;var q=t.Center(k)-p;float ds=q.X*q.X+q.Z*q.Z+q.Y*q.Y*.25f;if(ds<d){d=ds;best=k;}}
        return best;
    }
    public static int Ahead(this Track t,int i,int n) {int last=t.Rows.Length-1;return t.Loop>0?(i+n)%last:Math.Clamp(i+n,0,last);}
    public static Color Hex(string s) {uint x=Convert.ToUInt32(s,16);return new Color((byte)(x>>16),(byte)(x>>8),(byte)x);}
}
