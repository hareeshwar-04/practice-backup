def gf_mul(a, b):
    result = 0

    for _ in range(8):
        if b & 1:
            result ^= a

        if a & 0x80:
            a = ((a << 1) ^ 0x1B) & 0xFF
        else:
            a = (a << 1) & 0xFF

        b >>= 1

    return result


def gf_inverse(a):
    if a == 0:
        return 0

    result = 1

    for _ in range(254):
        result = gf_mul(result, a)

    return result


def rotl8(x, n):
    return ((x << n) | (x >> (8 - n))) & 0xFF


def aes_sbox(byte):

    byte &= 0xFF

    # Multiplicative inverse
    inv = gf_inverse(byte)

    # Affine transformation
    sbox = (
        inv
        ^ rotl8(inv, 1)
        ^ rotl8(inv, 2)
        ^ rotl8(inv, 3)
        ^ rotl8(inv, 4)
        ^ 0x63
    )

    return sbox


# Take input from user
x = input("Enter byte in hexadecimal (e.g. 53): ")

# Convert hexadecimal string to integer
x = int(x, 16)

result = aes_sbox(x)

print(f"Input : 0x{x:02X}")
print(f"S-box : 0x{result:02X}")