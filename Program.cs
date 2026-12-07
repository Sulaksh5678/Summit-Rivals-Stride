using System.Diagnostics;
using Stride.BepuPhysics;
using Stride.BepuPhysics.Definitions;
using Stride.BepuPhysics.Definitions.Colliders;
using Stride.CommunityToolkit.Bepu;
using Stride.CommunityToolkit.Engine;
using Stride.CommunityToolkit.Rendering;
using Stride.CommunityToolkit.Rendering.Overlay;
using Stride.Core.Mathematics;
using Stride.Engine;
using Stride.Graphics;
using Stride.Input;
using Stride.Rendering;

var root=Path.Combine(AppContext.BaseDirectory,"Assets");
var catalog=Catalog.Load(root);
if(args.Contains("--validate-assets")){
    int cars=0,tracks=0,scenery=0;
    foreach(var c in catalog.Cars.Where(c=>c.Available)){
        foreach(var p in new[]{Path.Combine(root,"Cars",$"car_{c.Id}.srm"),Path.Combine(root,"Cars",$"car_{c.Id}_low.srm")}.Where(File.Exists)){
            var parts=OriginalAssets.ReadCar(p);if(parts.Count!=5)throw new InvalidDataException(p);cars++;
        }
    }
    foreach(var m in catalog.Maps){var t=OriginalAssets.ReadTrack(Path.Combine(root,"Tracks",$"{m.Id}.jsonl"));if(t.Rows.Length<3||t.Rows.Any(r=>r.Length!=t.Rows[0].Length))throw new InvalidDataException(m.Name);tracks++;
        if(m.Imported)scenery+=OriginalAssets.ReadScenery(Path.Combine(root,"Maps",m.Id.ToString())).Count;
        else OriginalAssets.ReadTrack(Path.Combine(root,"Tracks",$"{m.Id}-terrain.jsonl"));}
    Console.WriteLine($"Validated {cars} car variants, {tracks} courses and {scenery} imported scenery batches.");return;
}
var options=RaceOptions.Parse(args);
var selected=catalog.Cars.SingleOrDefault(c=>c.Id==options.Car&&c.Available)??throw new ArgumentException("Car model is not available in this export. See launcher.");
var map=catalog.Maps.Single(m=>m.Id==options.Map);var quality=Quality.All[options.Quality];
var track=OriginalAssets.ReadTrack(Path.Combine(root,"Tracks",$"{map.Id}.jsonl"));
var race=new RaceState();
using var game=new Game();
game.IsFixedTimeStep=false;
game.GraphicsDeviceManager.PreferredBackBufferWidth=options.Width>0?options.Width:quality.Width;
game.GraphicsDeviceManager.PreferredBackBufferHeight=options.Height>0?options.Height:quality.Height;
game.GraphicsDeviceManager.SynchronizeWithVerticalRetrace=options.Vsync;
var racers=new List<VehicleController>();var bodies=new List<Entity>();
var chunks=new List<(int Center,Entity[] Visuals)>();
RaceAudio? audio=null;
var textures=(TextureLoader?)null;var cameraReady=false;float hudTimer=0,avgFrame=0;
var timing=Stopwatch.StartNew();long lastFrame=timing.ElapsedTicks;
string Texture(string file){var name=Path.GetFileNameWithoutExtension(file);var folder=Path.Combine(root,"Textures");var low=Path.Combine(folder,name+"_preview.jpg");return quality.SmallTextures&&File.Exists(low)?low:Path.Combine(folder,file);}
string asphalt=Texture(map.Surface=="snow"?"road_alpine_2k.jpg":map.Surface=="sand"?"road_desert_2k.jpg":map.Id==4?"highway_wet_2k.jpg":"highway_asphalt_2k.jpg");
string shoulder=Texture(map.Surface=="snow"?"hd_road_snow.jpg":map.Surface=="sand"?"hd_road_desert.jpg":"hd_soil_autumn.jpg");
var sky=new GradientSkyboxSetup{Zenith=CourseMath.Hex(map.Sky),Horizon=CourseMath.Hex(map.Horizon)};
game.Run(new SceneSetup3D { Camera=CameraSetup.Perspective(),Ground=null,Lighting=LightingSetup.Directional(15,quality.Shadows), Skybox=sky,
    Msaa=quality.AA==4?MultisampleCount.X4:quality.AA==2?MultisampleCount.X2:MultisampleCount.None,
    WindowTitle="SUMMIT RIVALS // STRIDE",Resizable=true }.UseBepu(),
    start:scene=>{
        textures=new TextureLoader(game.GraphicsDevice);
        audio=new RaceAudio(game,root);
        var camera=game.GetCameraEntity().Get<CameraComponent>();camera.NearClipPlane=.35f;camera.FarClipPlane=quality.FarClip;camera.VerticalFieldOfView=65f;
        Track? terrain=map.Imported?null:OriginalAssets.ReadTrack(Path.Combine(root,"Tracks",$"{map.Id}-terrain.jsonl"));
        for(int start=0;start<track.Rows.Length-1;start+=64){
            int end=Math.Min(track.Rows.Length-1,start+64);var visuals=new List<Entity>();
            var road=OriginalAssets.RoadModel(game,track,textures,asphalt,shoulder,start,end);
            var roadEntity=new Entity($"Road {start}"){new ModelComponent(road),new StaticComponent{Collider=new MeshCollider{Model=road}}};scene.Entities.Add(roadEntity);
            var marks=new Entity($"Road markings {start}"){new ModelComponent(OriginalAssets.Markings(game,track,start,end))};scene.Entities.Add(marks);visuals.Add(marks);
            if(terrain!=null){var land=new Entity($"Terrain {start}"){new ModelComponent(OriginalAssets.RoadModel(game,terrain,textures,asphalt,shoulder,start,end,true))};scene.Entities.Add(land);visuals.Add(land);
                var decoration=TrackDecor.Build(game,terrain,map,start,end,options.Quality);if(decoration.Meshes.Count>0){var e=new Entity($"Scenery {start}"){new ModelComponent(decoration)};scene.Entities.Add(e);visuals.Add(e);}}
            chunks.Add(((start+end)/2,visuals.ToArray()));
        }
        if(map.Imported){var batches=OriginalAssets.ReadScenery(Path.Combine(root,"Maps",map.Id.ToString()),quality.SmallTextures);
            // Each source batch has its own bounds so the renderer can cull it, rather than rendering one entire map as a single object.
            foreach(var batch in batches){var model=OriginalAssets.RenderScenery(game,[batch],textures);if(model.Meshes.Count>0)scene.Entities.Add(new Entity("Original scenery"){new ModelComponent(model)});}}
        var pads=new List<BoostPad>();
        for(int distance=180;distance<track.Length-16;distance+=180){int r=track.Index(distance);if(r>=track.Rows.Length-1)continue;
            float lane=new[]{-1.9f,1.9f,0f}[(distance/180)%3];var pad=new Entity($"Nitro {distance}"){new ModelComponent(OriginalAssets.PadModel(game,track.Rows[r],track.Rows[r+1]))};pad.Transform.Position=track.Point(r,lane)+Vector3.UnitY*.075f;scene.Entities.Add(pad);pads.Add(new BoostPad(pad,r,lane));}
        var available=catalog.Cars.Where(c=>c.Available).ToArray();
        var models=new Dictionary<(int,bool),List<(CarPart Part,Model Model)>>();
        for(int slot=0;slot<=options.Opponents;slot++){
            var spec=slot==0?selected:available[(Array.IndexOf(available,selected)+slot)%available.Length];bool low=quality.ReducedCars||slot!=0;
            var key=(spec.Id,low);if(!models.TryGetValue(key,out var visualModels)){
                string p=Path.Combine(root,"Cars",$"car_{spec.Id}{(low?"_low":"")}.srm");if(!File.Exists(p))p=Path.Combine(root,"Cars",$"car_{spec.Id}.srm");
                visualModels=OriginalAssets.ReadCar(p,CourseMath.Hex(spec.Paint)).Select(part=>(part,OriginalAssets.RenderCar(game,part))).ToList();models[key]=visualModels;
            }
            int row=track.Index(slot<2?14:3.5f);var car=new Entity(slot==0?"Player":"Rival "+slot);car.Transform.Position=track.Point(row,slot%2==0?-1.85f:1.85f)+Vector3.UnitY*VehicleController.RideHeight;car.Transform.Rotation=Quaternion.RotationY(track.Heading(row));
            var body=new BodyComponent{Collider=new CompoundCollider{Colliders={new BoxCollider{Size=new Vector3(spec.HalfWidth*1.76f,.45f,spec.HalfLength*1.80f),Mass=VehicleController.Mass}}},CollisionLayer=CollisionLayer.Layer2,InterpolationMode=InterpolationMode.Interpolated,FrictionCoefficient=.16f};car.Add(body);
            var wheels=new List<Wheel>();foreach(var (part,model) in visualModels){var visual=new Entity(part.Name){new ModelComponent(model)};visual.Transform.Position=part.Center-Vector3.UnitY*VehicleController.RideHeight;visual.Transform.Parent=car.Transform;
                if(part.Name is "FL" or "FR" or "RL" or "RR"){
                    var measured=spec.Wheels.MinBy(w=>Vector3.DistanceSquared(part.Center,new Vector3(w[0],w[1],w[2])))!;
                    wheels.Add(new Wheel(visual,visual.Transform.Position,part.Name.StartsWith('F'),measured[3]));}}
            if(wheels.Count!=4)throw new InvalidDataException($"{spec.Name}: expected 4 wheels.");var controller=new VehicleController(body,wheels.ToArray(),track,spec,map,slot,pads.ToArray(),race,map.Loop?options.Laps:1);car.Add(controller);scene.Entities.Add(car);racers.Add(controller);bodies.Add(car);
        }
        var overlay=TextOverlay.GetOrCreate(game);overlay.BackgroundColor=new Color(8,14,22,210);overlay.AddSection("Race",()=>[
            new("SUMMIT RIVALS  /  STRIDE",Color.Cyan),new(map.Name,Color.White),
            new(race.Paused?"PAUSED":race.Countdown>0?$"START IN {Math.Ceiling(race.Countdown):0}":race.PlayerFinished?$"FINISHED   {racers[0].FinishTime:F2}s":$"{racers[0].Speed:000} KM/H    P{1+racers.Skip(1).Count(r=>r.Progress>racers[0].Progress)}/{racers.Count}",Color.White),
            new($"{(map.Loop?$"LAP {racers[0].Lap}/{options.Laps}":"COURSE")}    {race.Time:F1}s    {Math.Clamp(racers[0].Progress/(track.Loop>0?track.Loop*options.Laps:track.Length)*100,0,100):F0}%",Color.White),
            new(racers[0].Boost>0?$"NITRO  {racers[0].Boost:F1}s":racers[0].Drifting?"DRIFT":"READY",Color.Cyan),
            new($"{quality.Name.ToUpperInvariant()}   {1000/Math.Max(.1f,avgFrame):F0} FPS estimate   {avgFrame:F1} ms",Color.LightGreen),
            new("A accelerate | Z brake/reverse | arrows steer",Color.White),new("Z + arrow drift | R reset | P pause | F5 restart | M mute | Esc exit",Color.White)]);
        lastFrame=timing.ElapsedTicks;
    },
    update:(_,time)=>{
        if(racers.Count==0)return;
        var now=timing.ElapsedTicks;
        if(options.Fps>0&&!options.Vsync){double remaining=1d/options.Fps-(now-lastFrame)/(double)Stopwatch.Frequency;if(remaining>.002)Thread.Sleep(Math.Max(0,(int)(remaining*1000)-1));now=timing.ElapsedTicks;}
        float ms=(now-lastFrame)*1000f/Stopwatch.Frequency;lastFrame=now;if(ms>0&&ms<500)avgFrame=avgFrame==0?ms:avgFrame*.94f+ms*.06f;
        float dt=Math.Clamp((float)time.Elapsed.TotalSeconds,0,.10f);var input=game.Input;var player=racers[0];
        if(input.IsKeyPressed(Keys.Escape)){game.Exit();return;}
        if(input.IsKeyPressed(Keys.P))race.Paused=!race.Paused;
        if(input.IsKeyPressed(Keys.M))audio?.ToggleMute();
        if(input.IsKeyPressed(Keys.F5)){race.Countdown=3.5f;race.Time=0;race.Paused=race.PlayerFinished=false;foreach(var r in racers)r.Reset(true);cameraReady=false;}
        if(!race.Paused){if(race.Countdown>0)race.Countdown=Math.Max(0,race.Countdown-dt);else if(!race.PlayerFinished)race.Time+=dt;}
        player.Throttle=input.IsKeyDown(Keys.A);player.Brake=input.IsKeyDown(Keys.Z);player.Steer=(input.IsKeyDown(Keys.Right)?1:0)-(input.IsKeyDown(Keys.Left)?1:0);
        if(input.IsKeyPressed(Keys.R)){player.Reset();cameraReady=false;}
        audio?.Update(player,race);
        var car=bodies[0];var camera=game.GetCameraEntity().Transform;var forward=Vector3.Transform(-Vector3.UnitZ,car.Transform.Rotation);forward.Y=0;if(forward.LengthSquared()<.001f)forward=track.Along(player.Row);else forward.Normalize();
        var target=car.Transform.Position+Vector3.UnitY*.85f;var desired=target-forward*(6.5f+Math.Min(1.8f,player.Speed/180f))+Vector3.UnitY*2.5f;
        float blend=cameraReady?1-MathF.Exp(-10f*dt):1;camera.Position=Vector3.Lerp(camera.Position,desired,blend);var look=target+forward*3.5f-camera.Position;
        camera.Rotation=Quaternion.RotationYawPitchRoll(MathF.Atan2(-look.X,-look.Z),MathF.Atan2(look.Y,MathF.Sqrt(look.X*look.X+look.Z*look.Z)),0);cameraReady=true;
        hudTimer+=dt;if(hudTimer>=.25f){hudTimer=0;int maxRow=track.Rows.Length-1;foreach(var ch in chunks){int delta=Math.Abs(ch.Center-player.Row);if(track.Loop>0)delta=Math.Min(delta,maxRow-delta);bool show=delta*2<quality.SceneryRange+128;foreach(var e in ch.Visuals)e.Get<ModelComponent>().Enabled=show;}}
    });
audio?.Dispose();
textures?.Dispose();
