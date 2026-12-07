using Stride.Audio;
using Stride.CommunityToolkit.Audio;
using Stride.Engine;

internal sealed class RaceAudio : IDisposable
{
    private readonly Dictionary<string,SoundInstance> sounds=new();
    private int previousCount=4;
    private float previousBoost;
    private bool muted;
    public RaceAudio(Game game,string assets) {
        try {
            foreach(var name in new[]{"motor_low","motor_high","skid","race","tick","pickup","go"}) {
                string p=Path.Combine(assets,"Audio","Runtime",name+".wav");if(!File.Exists(p))continue;
                var s=game.Audio.LoadWav(p).CreateInstance();s.IsLooping=name is "motor_low" or "motor_high" or "skid" or "race";s.Volume=0;sounds.Add(name,s);
                if(s.IsLooping)s.Play();
            }
        } catch(Exception ex) {Console.Error.WriteLine("Optional audio initialization: "+ex.Message);}
    }
    public void ToggleMute()=>muted=!muted;
    void Volume(string name,float volume){if(sounds.TryGetValue(name,out var s))s.Volume=muted?0:Math.Clamp(volume,0,1);}
    void OneShot(string name,float volume){if(!sounds.TryGetValue(name,out var s)||muted)return;s.Stop();s.Volume=volume;s.Play();}
    public void Update(VehicleController car,RaceState race){
        float speed=Math.Clamp(car.Speed/230f,0,1);float active=race.Paused?0:1;
        Volume("motor_low",(.10f+.23f*(1-speed))*active);Volume("motor_high",(.02f+.48f*speed)*active);
        Volume("skid",car.Drifting?.32f*active:0);Volume("race",.19f*active);
        int count=(int)Math.Ceiling(race.Countdown);if(count<previousCount){OneShot(count<=0?"go":"tick",.45f);}previousCount=count;
        if(car.Boost>previousBoost+.5f)OneShot("pickup",.5f);previousBoost=car.Boost;
    }
    public void Dispose(){foreach(var s in sounds.Values)s.Dispose();sounds.Clear();}
}
