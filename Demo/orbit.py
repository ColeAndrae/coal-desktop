from math import hypot

# Unit gravity, one step per tick.
def trace(speed, steps=2400):
    x, y = 1.0, 0.0
    vx, vy = 0.0, speed
    dt = 0.01

    for _ in range(steps):
        force = dt / hypot(x, y) ** 3
        vx -= x * force
        vy -= y * force
        x += vx * dt
        y += vy * dt
        yield x, y


if __name__ == "__main__":
    for speed in (0.80, 1.00, 1.12):
        path = trace(speed)
        peak = max(hypot(x, y) for x, y in path)
        print(f"v = {speed:.2f}    peak = {peak:.3f}")
