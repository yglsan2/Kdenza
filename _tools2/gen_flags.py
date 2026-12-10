# Génère des PNG de drapeaux (assets/flags/<code>.png) pour remplacer les emoji
# (Windows affiche les emoji drapeaux comme les lettres "FR"/"GB").
from PIL import Image, ImageDraw
import os

OUT = os.path.join('assets', 'flags')
os.makedirs(OUT, exist_ok=True)
W, H = 48, 36  # ratio 4:3

def save(img, code):
    img.save(os.path.join(OUT, code + '.png'))

def flag_fr():
    img = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W//3, H], fill=(0, 85, 164))
    d.rectangle([W//3, 0, 2*W//3, H], fill=(255, 255, 255))
    d.rectangle([2*W//3, 0, W, H], fill=(239, 65, 53))
    return img

def flag_gb():
    # Union Jack simplifié : fond bleu, croix blanches, croix rouges
    img = Image.new('RGB', (W, H), (1, 33, 105))
    d = ImageDraw.Draw(img)
    # diagonales blanches
    d.line([0, 0, W, H], fill=(255, 255, 255), width=7)
    d.line([W, 0, 0, H], fill=(255, 255, 255), width=7)
    # diagonales rouges (plus fines, centrées)
    d.line([0, 0, W, H], fill=(207, 20, 43), width=2)
    d.line([W, 0, 0, H], fill=(207, 20, 43), width=2)
    # croix blanche verticale/horizontale
    d.rectangle([W//2 - 8, 0, W//2 + 8, H], fill=(255, 255, 255))
    d.rectangle([0, H//2 - 8, W, H//2 + 8], fill=(255, 255, 255))
    # croix rouge
    d.rectangle([W//2 - 4, 0, W//2 + 4, H], fill=(207, 20, 43))
    d.rectangle([0, H//2 - 4, W, H//2 + 4], fill=(207, 20, 43))
    return img

save(flag_fr(), 'fr')
save(flag_gb(), 'gb')
print('flags écrits dans', OUT)
