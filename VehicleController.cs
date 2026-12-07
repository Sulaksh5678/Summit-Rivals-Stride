using Stride.BepuPhysics;
using Stride.BepuPhysics.Components;
using Stride.BepuPhysics.Definitions;
using Stride.Core.Mathematics;
using Stride.Engine;

internal sealed record Wheel(Entity Visual, Vector3 Rest, bool Front, float Radius);
internal sealed record BoostPad(Entity Visual, int Row, float Lane);
internal sealed class RaceState { public float Countdown=3.5f; public float Time; public bool PlayerFinished; public bool Paused; }

internal sealed class VehicleController(BodyComponent body, Wheel[] wheels, Track track, CarSpec spec, MapSpec map, int slot, BoostPad[] pads, RaceState race, int laps)
    : StartupScript, ISimulationUpdate
{
    internal const float Mass=1450f, RideHeight=.66f;
    private const float Travel=.37f;
    private float spin, steering, drift, boostRemaining, resetTimer, stalled;
    private readonly Dictionary<int,float> lastPickup=new();
    private int row=track.Index(slot<2?14:3.5f);
    private int lap=0;
    private float progress=slot<2?14:3.5f;
    private float maxProgress=slot<2?14:3.5f;
    private readonly float preferredLane=slot%2==0?-1.85f:1.85f;
    internal bool Throttle {get;set;}
    internal bool Brake {get;set;}
    internal float Steer {get;set;}
    internal float Speed => body.LinearVelocity.Length()*3.6f;
    internal float Progress => maxProgress;
    internal int Row => row;
    internal int Lap => Math.Min(laps,lap+1);
    internal float Boost => boostRemaining;
    internal bool Drifting => drift>.2f;
    internal bool Finished {get;private set;}
    internal float FinishTime {get;private set;}
    public override void Start() { }
    internal void Reset(bool grid=false)
    {
        if(grid){row=track.Index(slot<2?14:3.5f);lap=0;progress=slot<2?14:3.5f;maxProgress=progress;Finished=false;FinishTime=0;lastPickup.Clear();}
        else row=Math.Clamp(row,track.Index(4),track.Rows.Length-2);
        body.Position=track.Point(row,preferredLane)+Vector3.UnitY*RideHeight;
        body.Orientation=Quaternion.RotationY(track.Heading(row));
        body.LinearVelocity=Vector3.Zero;body.AngularVelocity=Vector3.Zero;
        steering=drift=boostRemaining=stalled=0;resetTimer=.65f;
    }
    private void DriveAI(Vector3 forward,float speed)
    {
        int look=track.Ahead(row,Math.Clamp((int)(Math.Abs(speed)*.32f)+6,7,24));
        float lane=preferredLane*.65f;var delta=track.Point(look,lane)-body.Position;delta.Y=0;
        if(delta.LengthSquared()<.1f)delta=track.Along(row);else delta.Normalize();
        var right=Vector3.Cross(forward,Vector3.UnitY);
        float angle=MathF.Atan2(Vector3.Dot(delta,right),Vector3.Dot(delta,forward));
        Steer=Math.Clamp(angle*2.25f,-1,1);
        float bend=0;for(int j=5;j<=30;j+=5){var f1=track.Along(track.Ahead(row,j-5));var f2=track.Along(track.Ahead(row,j));bend=Math.Max(bend,MathF.Acos(Math.Clamp(Vector3.Dot(f1,f2),-1,1))/10f);}
        float limit=Math.Min(spec.TopSpeed*(.78f+.025f*slot),MathF.Sqrt(10.4f*map.Grip/Math.Max(.003f,bend)));
        if(Math.Abs(angle)>.45f)limit=Math.Min(limit,14f);
        Throttle=speed<limit;Brake=speed>limit+2.5f;
        if(speed<1.5f&&race.Countdown<=0)stalled+=1f/60f;else stalled=0;
        if(stalled>4f)Reset();
    }
    public void SimulationUpdate(BepuSimulation simulation,float dt)
    {
        if(dt<=0||!float.IsFinite(dt))return;
        resetTimer=Math.Max(0,resetTimer-dt);
        var up=Vector3.Transform(Vector3.UnitY,body.Orientation);var forward=Vector3.Transform(-Vector3.UnitZ,body.Orientation);
        float speed=Vector3.Dot(body.LinearVelocity,forward);
        var old=row;row=track.Nearest(body.Position,row,16);
        float lane=Vector3.Dot(body.Position-track.Center(row),track.Across(row));
        if(body.Position.Y<track.Center(row).Y-5||Math.Abs(lane)>track.Width+8||up.Y<-.2f){Reset();return;}
        if(race.Countdown<=0&&!race.Paused&&!Finished&&resetTimer<=0){
            int diff=row-old;int count=track.Rows.Length-1;
            if(track.Loop>0){if(diff < -count/2){diff+=count;lap++;}else if(diff>count/2){diff-=count;lap=Math.Max(0,lap-1);}}
            if(Math.Abs(diff)<=16)progress+=diff*2;
            maxProgress=Math.Max(maxProgress,progress);
            float target=track.Loop>0?track.Loop*laps:track.Length;
            if(maxProgress>=target-1f){Finished=true;FinishTime=race.Time;if(slot==0)race.PlayerFinished=true;}
        }
        if(slot!=0)DriveAI(forward,speed);
        bool active=race.Countdown<=0&&!race.Paused&&!Finished&&resetTimer<=0;
        bool throttle=Throttle&&active, brake=Brake&&active;float steer=active?Steer:0;
        bool hold=!active;
        if(hold){body.LinearVelocity*=Math.Max(0,1-dt*12f);body.AngularVelocity*=Math.Max(0,1-dt*10f);}
        float targetSteer=steer*MathUtil.Lerp(.60f,.105f,Math.Clamp(MathF.Abs(speed)/65f,0,1));
        steering+=(targetSteer-steering)*Math.Min(1,dt*10);
        bool sliding=slot==0&&brake&&Math.Abs(steer)>.1f&&speed>8;
        drift+=((sliding?1f:0f)-drift)*Math.Min(1,dt*6);
        spin=MathF.IEEERemainder(spin-speed/Math.Max(.1f,spec.Radius)*dt,MathUtil.TwoPi);
        if(brake&&!sliding)boostRemaining=0;boostRemaining=Math.Max(0,boostRemaining-dt);
        bool supported=false;
        foreach(var wheel in wheels){
            var localMount=wheel.Rest+Vector3.UnitY*.16f;var mount=body.Position+Vector3.Transform(localMount,body.Orientation);
            float length=Travel;float radius=wheel.Radius;
            if(simulation.RayCast(mount,-up,radius+Travel,out var hit,CollisionMask.Everything & ~CollisionMask.Layer2)&&hit.Distance>=radius*.15f&&hit.Collidable?.Entity!=body.Entity){
                supported=true;length=hit.Distance-radius;var offset=mount-up*hit.Distance-body.Position;
                var velocity=body.LinearVelocity+Vector3.Cross(body.AngularVelocity,offset);var normal=hit.Normal;
                if(normal.Y<0)normal=-normal;
                float load=Math.Clamp((Travel-length)*23500f-Vector3.Dot(velocity,normal)*2600f,0,12000f);
                var axle=wheel.Front?Vector3.Transform(forward,Quaternion.RotationAxis(up,-steering)):forward;
                axle-=normal*Vector3.Dot(axle,normal);if(axle.LengthSquared()<1e-7f)continue;axle.Normalize();var lateral=Vector3.Cross(axle,normal);
                float longitudinal=Vector3.Dot(velocity,axle);
                float drive=hold ? -Math.Clamp(longitudinal*1900,-4200,4200) : brake&&!sliding ? (speed>.7f?-Math.Min(speed*2400,4800):speed> -8?-1800:0)
                    : throttle ? Mass*spec.Acceleration*.25f*.70f*Math.Clamp((spec.TopSpeed-speed)/12f,0,1) : -longitudinal*20f;
                if(sliding&&!wheel.Front)drive=-Math.Clamp(longitudinal*95,-1200,1200);
                float grip=spec.Grip*map.Grip;float lateralLimit=load*grip*(wheel.Front?1:1-drift*.58f);
                float side=Math.Clamp(-Vector3.Dot(velocity,lateral)*2250,-lateralLimit,lateralLimit);
                float demand=MathF.Sqrt(drive*drive+side*side);float scale=demand>1?Math.Min(1,load*grip/demand):1;
                body.ApplyImpulse((normal*load+(axle*drive+lateral*side)*scale)*dt,offset);
            }
            wheel.Visual.Transform.Position=localMount-Vector3.UnitY*Math.Clamp(length,-.055f,Travel);
            wheel.Visual.Transform.Rotation=Quaternion.RotationY(wheel.Front?-steering:0)*Quaternion.RotationX(spin);
        }
        if(supported&&active&&!brake&&speed>=0){
            foreach(var pad in pads){
                if(Math.Abs(pad.Row-row)>3||Vector3.DistanceSquared(body.Position,pad.Visual.Transform.Position)>5.5f)continue;
                if(lastPickup.TryGetValue(pad.Row,out var last)&&race.Time-last<8f)continue;
                lastPickup[pad.Row]=race.Time;boostRemaining=5f;break;
            }
            if(boostRemaining>0){float ramp=Math.Clamp((5-boostRemaining)/.85f,0,1);float acc=.35f+4.6f*ramp*ramp*(3-2*ramp);body.ApplyImpulse(forward*(Mass*acc*dt*Math.Clamp((spec.TopSpeed+12-speed)/8,0,1)),Vector3.Zero);}
        }
        // A compliant boundary restores lateral clearance without killing longitudinal speed.
        float safe=track.Width-spec.HalfWidth-.20f;float excess=Math.Abs(lane)-safe;
        if(excess>0){var n=track.Across(row)*MathF.Sign(lane);float outSpeed=Vector3.Dot(body.LinearVelocity,n);float force=Math.Clamp(excess*10500+Math.Max(0,outSpeed)*Mass*6,0,Mass*35);body.ApplyImpulse(-n*force*dt,Vector3.Zero);}
        var vel=body.LinearVelocity;var horizontal=new Vector3(vel.X,0,vel.Z);float drag=horizontal.Length()*.22f;
        body.ApplyImpulse(-horizontal*drag*dt,Vector3.Zero);
        var angular=body.AngularVelocity;var tilt=Vector3.Cross(up,Vector3.UnitY);var rollPitch=angular-Vector3.UnitY*angular.Y;
        body.AngularVelocity=angular+(tilt*(supported?3.4f:1.3f)-rollPitch*2.6f)*dt;
    }
    public void AfterSimulationUpdate(BepuSimulation simulation,float dt) { }
}
