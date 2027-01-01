// Une manette, simulée par SDL : ce qu'elle dit arrive jusqu'au joueur.
import core;
import maths.space;
import native.sdl;
import platform.controls;
import platform.screen;
import runtime.kinds;
import scene;
import physics;

test "une manette se branche, dirige le joueur, et se débranche" {
    // Sans cela, une manette ne parle qu'à la fenêtre que l'on regarde, et celle-ci est cachée.
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    let screen = Screen("Manette", 320, 200, true);
    let id = SDL_AttachVirtualJoystick(SDL_VirtualJoystickDesc { version: 136, type: SDL_JOYSTICK_TYPE_GAMEPAD, naxes: 6, nbuttons: 15, name: "Essai" });
    check(id != 0);
    let pad = SDL_OpenJoystick(id);
    screen.read();
    screen.read();
    let w = newWorld(screen.input);
    let floor = w.add("Sol", vec(0, -0.5, 0));
    floor.scale = vec(40, 1, 40);
    floor.add(Collider { });
    let me = w.add("Joueur", vec(0, 0.9, 0));
    me.add(CharacterController { });
    let play = (steps: int) => { for (let i in 1..steps) { w.update(1.0 / 60); } };
    play(30);
    check(screen.input.ahead() == 0);
    SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_LEFTY, -32768);
    screen.read();
    check(screen.input.ahead() == 1);
    play(60);
    check(me.position.z < -3);
    // Le manche à moitié : deux fois moins vite.
    SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_LEFTY, -18842);
    screen.read();
    check(abs(screen.input.ahead() - 0.5) < 0.01);
    play(60);
    let from = me.position.z;
    play(60);
    check(abs(from - me.position.z - 2.25) < 0.1);
    SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_LEFTY, 0);
    SDL_SetJoystickVirtualAxis(pad, SDL_GAMEPAD_AXIS_RIGHTX, 32767);
    SDL_SetJoystickVirtualButton(pad, SDL_GAMEPAD_BUTTON_SOUTH, true);
    screen.read();
    check(screen.input.wasPressed(JUMP) && screen.input.pressed() == "Pad Look Right");
    let turn = me.rotation.y;
    play(30);
    check(abs(turn - me.rotation.y - 85) < 1 && me.position.y > 1.2);
    SDL_DetachVirtualJoystick(id);
    screen.read();
    screen.read();
    check(!screen.input.isDown(JUMP) && screen.input.between(LOOK_LEFT, LOOK_RIGHT) == 0);
}
