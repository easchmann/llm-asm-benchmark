# ni_flattening: compute shock-capturing flattening coefficients.
#
# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# q layout: 7 doubles per cell, cells -2 .. n+1:
#   density, x-velocity, y-velocity, z-velocity, pressure, gamma, internal energy
# Let B = q + 56*(i+2) be the byte address of cell i's first field:
#   p[i-2] = [B-80]   p[i-1] = [B-24]   p[i] = [B+32]   p[i+1] = [B+88]   p[i+2] = [B+144]
#   u[i]   = [B+8]    u[i+1] = [B+64]   gamma[i] = [B+40]

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    mov     r8, rdi                     # r8 = n (loop counter)
    test    r8, r8
    je      .Ldone                      # safety (n >= 1 per spec)
    lea     rcx, [rsi + 112]            # rcx = base of cell i (starts at cell 0)

.Lloop:
    # d = |p[i+1] - p[i-1]|
    vmovsd  xmm0, [rcx + 88]            # p[i+1]
    vsubsd  xmm0, xmm0, [rcx - 24]      # p[i+1] - p[i-1]
    vandpd  xmm0, xmm0, .Labsmask(%rip) # |d|

    # den = max(|p[i+2] - p[i-2]|, 1e-99)
    vmovsd  xmm1, [rcx + 144]           # p[i+2]
    vsubsd  xmm1, xmm1, [rcx - 80]      # p[i+2] - p[i-2]
    vandpd  xmm1, xmm1, .Labsmask(%rip) # |...|
    vmaxsd  xmm1, xmm1, .Leps(%rip)     # floor at 1e-99

    vdivsd  xmm1, xmm0, xmm1            # b = d / den

    # t1 = clamp((0.85 - b) / 0.10, 0, 1)
    vmovsd  xmm2, .Lc085(%rip)
    vsubsd  xmm2, xmm2, xmm1            # 0.85 - b
    vmulsd  xmm2, xmm2, .Lten(%rip)     # (0.85 - b)/0.10
    vxorpd  xmm3, xmm3, xmm3            # 0.0
    vmaxsd  xmm2, xmm2, xmm3            # clamp low: >= 0
    vminsd  xmm2, xmm2, .Lone(%rip)     # clamp high: <= 1

    # z = d / (gamma[i] * p[i])
    vmovsd  xmm1, [rcx + 40]            # gamma[i]
    vmulsd  xmm1, xmm1, [rcx + 32]      # gamma[i] * p[i]
    vdivsd  xmm1, xmm0, xmm1            # z

    # t2 = (0.75 - z) / 0.50, capped at 1
    vmovsd  xmm0, .Lc075(%rip)
    vsubsd  xmm0, xmm0, xmm1            # 0.75 - z
    vaddsd  xmm0, xmm0, xmm0            # (0.75 - z)/0.50
    vminsd  xmm0, xmm0, .Lone(%rip)     # capped at 1

    # flat = max(t1, t2)  (<= 1 by construction)
    vmaxsd  xmm0, xmm0, xmm2

    # condition: u[i+1] < u[i]
    vmovsd  xmm1, [rcx + 64]            # u[i+1]
    vcmpsd  xmm1, xmm1, [rcx + 8], 1    # mask: all-ones if u[i+1] < u[i] (LT_OS)
    vblendvpd xmm0, xmm0, .Lone1(%rip), xmm1
                                            # lane 0: mask ? 1.0 : max(t1,t2)
    vmovsd  [rdx], xmm0                 # flat[i]

    add     rdx, 8                      # next output element
    add     rcx, 56                     # advance to next cell
    dec     r8
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff            # |x| mask, lane 0
    .quad 0x7fffffffffffffff            # |x| mask, lane 1
.Lone1:
    .double 1.0
    .double 1.0
    .align 8
.Leps:
    .double 1e-99
.Lc085:
    .double 0.85
.Lten:
    .double 10.0
.Lc075:
    .double 0.75
.Lone:
    .double 1.0
