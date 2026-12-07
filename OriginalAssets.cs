using System.Text.Json;
using Stride.CommunityToolkit.Engine;
using Stride.Core.Mathematics;
using Stride.CommunityToolkit.Rendering;
using Stride.Engine;
using Stride.Graphics;
using Stride.Rendering;
using Stride.Rendering.Materials;
using Stride.Rendering.Materials.ComputeColors;
using GpuBuffer = Stride.Graphics.Buffer;

internal sealed record Track(Vector3[][] Rows, Vector3 Spawn, float Heading, int Start, float Length, float Width, float Loop);
internal sealed record Geometry(VertexPositionNormalTexture[] Vertices, int[] Indices, Color Color, float Metalness, float Gloss, string? TexturePath = null, Color[]? VertexColors = null, bool TwoSided = false, float? AlphaCutoff = null);
internal sealed record CarPart(string Name, Vector3 Center, List<Geometry> Surfaces);

internal static class OriginalAssets
{
    public static Track ReadTrack(string path)
    {
        using var reader = File.OpenText(path);
        using var meta = JsonDocument.Parse(reader.ReadLine()!);
        var root = meta.RootElement;
        var rows = new List<Vector3[]>();
        while (reader.ReadLine() is { } line)
            rows.Add(JsonSerializer.Deserialize<float[][]>(line)!.Select(Vector).ToArray());
        return new Track(rows.ToArray(), Vector(root.GetProperty("spawn").Deserialize<float[]>()!), root.GetProperty("heading").GetSingle(), root.GetProperty("start").GetInt32(), root.GetProperty("length").GetSingle(), root.GetProperty("width").GetSingle(), root.TryGetProperty("loop",out var loop) ? loop.GetSingle() : 0);
    }

    public static List<CarPart> ReadCar(string path, Color? paint = null)
    {
        using var reader = new BinaryReader(File.OpenRead(path));
        if (reader.ReadUInt32() != 0x314d5253) throw new InvalidDataException(path);
        var parts = new List<CarPart>();
        int count = reader.ReadByte();
        for (int p = 0; p < count; p++)
        {
            string name = System.Text.Encoding.UTF8.GetString(reader.ReadBytes(reader.ReadByte()));
            var center = ReadVector(reader);
            var surfaces = new List<Geometry>();
            int buckets = reader.ReadByte();
            for (int b = 0; b < buckets; b++)
            {
                int bucket = reader.ReadByte();
                int vertexCount = reader.ReadInt32();
                int indexCount = reader.ReadInt32();
                var positions = Enumerable.Range(0, vertexCount).Select(_ => ReadVector(reader)).ToArray();
                var normals = Enumerable.Range(0, vertexCount).Select(_ => ReadVector(reader)).ToArray();
                var colors = reader.ReadBytes(vertexCount * 4);
                var indices = Enumerable.Range(0, indexCount).Select(_ => reader.ReadInt32()).ToArray();
                if (colors.Length != vertexCount*4 || indices.Any(i=>i<0||i>=vertexCount)) throw new InvalidDataException(path);
                var vc = new Color[vertexCount];
                for(int j=0;j<vertexCount;j++) {
                    int o=j*4; var col=new Color(colors[o],colors[o+1],colors[o+2],(byte)255);
                    if(paint is { } pp && name=="body" && bucket==0) {
                        float shade=Math.Clamp(Math.Max(col.R,Math.Max(col.G,col.B))/255f,.52f,1f);
                        col=new Color((byte)(pp.R*shade),(byte)(pp.G*shade),(byte)(pp.B*shade));
                    } vc[j]=col;
                }
                surfaces.Add(new Geometry(MakeVertices(positions,normals,null),indices,Average(colors),
                    bucket==0?.48f:bucket==2?.15f:.12f, bucket==0?.86f:bucket==2?.93f:bucket==3?.72f:.42f, VertexColors:vc, TwoSided:bucket==2));
            }
            parts.Add(new CarPart(name, center, surfaces));
        }
        if (reader.BaseStream.Position != reader.BaseStream.Length) throw new InvalidDataException("Car payload length mismatch.");
        return parts;
    }

    public static List<Geometry> ReadScenery(string folder, bool preview = false)
    {
        using var json = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(folder, "mesh.json")));
        using var reader = new BinaryReader(File.OpenRead(Path.Combine(folder, "mesh.bin")));
        if (reader.ReadUInt32() != 0x314d504d) throw new InvalidDataException(folder);
        int count = reader.ReadInt32();
        if (count != json.RootElement.GetArrayLength()) throw new InvalidDataException("Scenery metadata mismatch.");
        var result = new List<Geometry>();
        for (int i = 0; i < count; i++)
        {
            int vertices = reader.ReadInt32();
            int indices = reader.ReadInt32();
            CheckArray(reader, vertices);
            var positions = Enumerable.Range(0, vertices).Select(_ => ReadVector(reader)).ToArray();
            CheckArray(reader, vertices);
            var normals = Enumerable.Range(0, vertices).Select(_ => ReadVector(reader)).ToArray();
            CheckArray(reader, vertices);
            var uv = Enumerable.Range(0, vertices).Select(_ => new Vector2(reader.ReadSingle(), reader.ReadSingle())).ToArray();
            CheckArray(reader, indices);
            var triangles = Enumerable.Range(0, indices).Select(_ => reader.ReadInt32()).ToArray();
            var material = json.RootElement[i];
            var rgba = material.GetProperty("color").Deserialize<float[]>()!;
            var texture = material.GetProperty("tex").GetString();
            if (!string.IsNullOrEmpty(texture) && !File.Exists(Path.Combine(folder, texture)))
                throw new InvalidDataException($"Missing texture {texture}");
            if (vertices > 0 && indices > 0)
                result.Add(new Geometry(MakeVertices(positions, normals, uv), triangles,
                    new Color(rgba[0], rgba[1], rgba[2], 1f), 0, 1 - material.GetProperty("roughness").GetSingle(),
                    string.IsNullOrEmpty(texture) ? null : Path.Combine(folder, preview && File.Exists(Path.Combine(folder,"preview",texture)) ? "preview" : "", texture), TwoSided:true, AlphaCutoff:material.GetProperty("alpha").GetString()=="MASK"?material.GetProperty("cutoff").GetSingle():null));
        }
        if (reader.BaseStream.Position != reader.BaseStream.Length) throw new InvalidDataException("Scenery payload length mismatch.");
        return result;
    }

    public static Model RenderCar(Game game, CarPart part) => Render(game, part.Surfaces);
    public static Model RenderScenery(Game game, List<Geometry> geometry, TextureLoader textures) => Render(game, geometry, textures);

    public static Model RoadModel(Game game, Track track, TextureLoader textures, string asphalt, string shoulder, int startRow, int endRow, bool terrain=false)
    {
        int cols=track.Rows[0].Length; int n=endRow-startRow+1;
        var vertices=new VertexPositionNormalTexture[n*cols]; var road=new List<int>();var side=new List<int>();
        for(int r=0;r<n;r++) for(int c=0;c<cols;c++) {
            int k=startRow+r;var across=track.Rows[k][Math.Min(c+1,cols-1)]-track.Rows[k][Math.Max(c-1,0)];
            var ahead=track.Rows[Math.Min(k+1,track.Rows.Length-1)][c]-track.Rows[Math.Max(k-1,0)][c];
            var normal=Vector3.Cross(across,ahead);if(normal.LengthSquared()>1e-8f)normal.Normalize();else normal=Vector3.UnitY;
            var p=track.Rows[k][c];int a=r*cols+c;vertices[a]=new VertexPositionNormalTexture(p,normal,new Vector2(p.X*.25f,p.Z*.25f));
            if(r+1>=n||c+1>=cols)continue;
            if(terrain&&c==cols/2-1)continue; // no duplicated road layer in the central gap
            bool paved=!terrain&&c>=cols/2-2&&c<cols/2+2;var target=paved?road:side;
            target.AddRange([a,a+cols,a+1,a+1,a+cols,a+cols+1]);
        }
        var geometry=new List<Geometry>();
        if(road.Count>0)geometry.Add(new Geometry(vertices,road.ToArray(),new Color(64,65,67),0,.28f,asphalt));
        if(side.Count>0)geometry.Add(new Geometry(vertices,side.ToArray(),new Color(90,89,75),0,.14f,shoulder));
        return Render(game,geometry,textures);
    }
    public static Model Markings(Game game, Track t,int start,int end)
    {
        var v=new List<VertexPositionNormalTexture>();var idx=new List<int>();
        void Strip(int row,float lane,float half,int length) {
            int next=Math.Min(row+length,end);if(next<=row)return;
            var p=t.Point(row,lane-half);var q=t.Point(row,lane+half);var a=t.Point(next,lane-half);var b=t.Point(next,lane+half);
            int n=v.Count;foreach(var x in new[]{p,q,a,b})v.Add(new VertexPositionNormalTexture(x+Vector3.UnitY*.026f,Vector3.UnitY,Vector2.Zero));
            idx.AddRange([n,n+2,n+1,n+1,n+2,n+3]);
        }
        for(int r=start;r<end;r++) {Strip(r,-t.Width+.2f,.055f,1);Strip(r,t.Width-.2f,.055f,1);if(r%4==0)Strip(r,0,.065f,2);}
        return Render(game,[new Geometry(v.ToArray(),idx.ToArray(),new Color(219,218,202),0,.12f)]);
    }

    public static Model PadModel(Game game, Vector3[] row, Vector3[] next)
    {
        var across = row[^1] - row[0];
        across.Normalize();
        var ahead = next[next.Length / 2] - row[row.Length / 2];
        ahead.Normalize();
        var points = new[] { -across, across, -across + ahead * 1.25f, across + ahead * 1.25f };
        return Render(game, [new Geometry(MakeVertices(points, Enumerable.Repeat(Vector3.UnitY, 4).ToArray(), null),
            [0, 2, 1, 1, 2, 3], new Color(31, 195, 255), 0.1f, 0.6f)]);
    }

    public static Model Render(Game game, List<Geometry> surfaces, TextureLoader? textures = null)
    {
        var model = new Model();
        var modelBounds=BoundingBox.Empty;
        foreach (var surface in surfaces)
        {
            if (surface.Vertices.Length == 0 || surface.Indices.Length == 0) continue;
            var bounds = BoundingBox.Empty;
            foreach (var vertex in surface.Vertices) bounds = BoundingBox.Merge(bounds, new BoundingBox(vertex.Position, vertex.Position));
            modelBounds=BoundingBox.Merge(modelBounds,bounds);
            var draw = new MeshDraw { PrimitiveType=PrimitiveType.TriangleList, DrawCount=surface.Indices.Length,
                IndexBuffer=new IndexBufferBinding(GpuBuffer.Index.New(game.GraphicsDevice,surface.Indices),true,surface.Indices.Length) };
            if(surface.VertexColors is { } colors) {
                var cv=surface.Vertices.Select((v,i)=>new VertexPositionNormalColor(v.Position,v.Normal,colors[i])).ToArray();
                draw.VertexBuffers=[new VertexBufferBinding(GpuBuffer.Vertex.New(game.GraphicsDevice,cv),VertexPositionNormalColor.Layout,cv.Length)];
            } else draw.VertexBuffers=[new VertexBufferBinding(GpuBuffer.Vertex.New(game.GraphicsDevice,surface.Vertices),VertexPositionNormalTexture.Layout,surface.Vertices.Length)];
            model.Meshes.Add(new Mesh { Draw=draw,BoundingBox=bounds,BoundingSphere=BoundingSphere.FromBox(bounds),MaterialIndex=model.Materials.Count });
            var descriptor=surface.TexturePath is { } path && textures!=null
                ? MaterialDescriptors.Textured(textures.Color(path),surface.Metalness,surface.Gloss)
                : MaterialDescriptors.Pbr(surface.Color,surface.Metalness,surface.Gloss);
            if(surface.VertexColors!=null)descriptor.Attributes.Diffuse=new MaterialDiffuseMapFeature(new ComputeVertexStreamColor());
            if(surface.TwoSided)descriptor.Attributes.CullMode=CullMode.None;
            if(surface.AlphaCutoff is float cutoff)descriptor.Attributes.Transparency=new MaterialTransparencyCutoffFeature{Alpha=new ComputeFloat(cutoff)};
            var material=game.CreateMaterial(descriptor);
            model.Materials.Add(new MaterialInstance(material));
        }
        if(model.Meshes.Count>0){model.BoundingBox=modelBounds;model.BoundingSphere=BoundingSphere.FromBox(modelBounds);}
        return model;
    }

    private static void CheckArray(BinaryReader reader, int count)
    {
        reader.ReadInt32();
        if (reader.ReadInt32() != count) throw new InvalidDataException("Invalid scenery array length.");
    }

    private static Vector3 Vector(float[] p) => new(p[0], p[1], p[2]);
    private static Vector3 ReadVector(BinaryReader reader) => new(reader.ReadSingle(), reader.ReadSingle(), reader.ReadSingle());
    private static VertexPositionNormalTexture[] MakeVertices(Vector3[] positions, Vector3[] normals, Vector2[]? uv)
        => positions.Select((p, i) => new VertexPositionNormalTexture(p, normals[i], uv?[i] ?? Vector2.Zero)).ToArray();

    private static Color Average(byte[] values)
    {
        if (values.Length == 0) return Color.Gray;
        long r = 0, g = 0, b = 0;
        for (int i = 0; i < values.Length; i += 4) { r += values[i]; g += values[i + 1]; b += values[i + 2]; }
        int count = values.Length / 4;
        return new Color((byte)(r / count), (byte)(g / count), (byte)(b / count));
    }
}
