//=============================================================================
// TeamBalanceDrawList  (package TeamBalanceTeams_V1)
// A drawing of the team display kept as a list of tiles and texts
// (TeamBalanceTeamsView: the timeline, the spectator view's panels), drawn
// again as it is while what it was drawn from is the same, instead of being
// worked out every frame. One array per field, not an array of structs:
// UnrealScript copies the whole struct (its text too) for each field read.
//=============================================================================
class TeamBalanceDrawList extends Object;

var array<Material> Tex;        // a tile of this picture (None: a text)
var array<float>    X, Y;       // where
var array<float>    W, H;       // ...the tile's size,
var array<float>    U, V;       // ...and its part of the picture
var array<float>    UL, VL;
var array<string>   Text;       // ...or the text,
var array<Font>     TextFont;   // ...its font
var array<float>    Scale;      // ...and size
var array<color>    Col;        // the colour

function Clear()
{
    Tex.Length = 0;
    X.Length = 0;
    Y.Length = 0;
    W.Length = 0;
    H.Length = 0;
    U.Length = 0;
    V.Length = 0;
    UL.Length = 0;
    VL.Length = 0;
    Text.Length = 0;
    TextFont.Length = 0;
    Scale.Length = 0;
    Col.Length = 0;
}

// A tile just drawn: part PU, PV (PUL x PVL) of M at PX, PY, PW x PH, in the
// canvas's colour.
function AddTile(Canvas C, Material M, float PX, float PY, float PW, float PH, float PU, float PV, float PUL,
                 float PVL)
{
    Add(C, M, PX, PY, PW, PH, PU, PV, PUL, PVL, "");
}

// A text just drawn at PX, PY, in the canvas's colour, font and size.
function AddText(Canvas C, string S, float PX, float PY)
{
    Add(C, None, PX, PY, 0, 0, 0, 0, 0, 0, S);
}

function Add(Canvas C, Material M, float PX, float PY, float PW, float PH, float PU, float PV, float PUL, float PVL,
             string S)
{
    local int i;

    i = Tex.Length;
    Tex[i] = M;
    X[i] = PX;
    Y[i] = PY;
    W[i] = PW;
    H[i] = PH;
    U[i] = PU;
    V[i] = PV;
    UL[i] = PUL;
    VL[i] = PVL;
    Text[i] = S;
    TextFont[i] = C.Font;
    Scale[i] = C.FontScaleX;
    Col[i] = C.DrawColor;
}

// Everything in the list, in order, as it was drawn.
function Draw(Canvas C)
{
    local int i;

    for (i = 0; i < Tex.Length; i++)
    {
        C.DrawColor = Col[i];
        C.SetPos(X[i], Y[i]);
        if (Tex[i] != None)
            C.DrawTile(Tex[i], W[i], H[i], U[i], V[i], UL[i], VL[i]);
        else
        {
            C.Font = TextFont[i];
            C.FontScaleX = Scale[i];
            C.FontScaleY = Scale[i];
            C.DrawText(Text[i]);
        }
    }
    C.FontScaleX = 1.0;
    C.FontScaleY = 1.0;
}
