# ni_flattening: compute shock-capturing flattening coefficients.
#
# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# q layout: 7 doubles per cell, cells -2 .. n+1:
#   density, x-velocity, y-velocity, z-velocity, pressure, gamma, internal energy
# Let B = q + 56*(i+2) be the byte address of cell i's first field:
#   p[i-2] =  80(%base) negative side: -80  p[i-1] = -24  p[i] = 32
#   p[i+1] = 88  p[i+2] = 144
#   u[i] = 8, u[i+1] = 64, gamma[i] = 40

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    mov     %rdi, %r8                     # r8 = n (loop counter)
    test    %r8, %r8
    je      .Ldone                        # safety (n >= 1 per spec)
    lea     112(%rsi), %rcx               # %rcx = base of cell i (starts at cell 0)

.Lloop:
    # d = |p[i+1] - p[i-1]|
    vmovsd  88(%rcx), %xmm0               # p[i+1]
    vsubsd  -24(%rcx), %xmm0, %xmm0       # p[i+1] - p[i-1]
    vandpd  .Labsmask(%rip), %xmm0, %xmm0 # |d|

    # den = max(|p[i+2] - p[i-2]|, 1e-99)
    vmovsd  144(%rcx), %xmm1              # p[i+2]
    vsubsd  -80(%rcx), %xmm1, %xmm1       # p[i+2] - p[i-2]
    vandpd  .Labsmask(%rip), %xmm1, %xmm1 # |...|
    vmaxsd  .Leps(%rip), %xmm1, %xmm1     # floor at 1e-99

    vdivsd  %xmm1, %xmm0, %xmm1           # b = d / den

    # t1 = clamp((0.85 - b) / 0.10, 0, 1)
    vmovsd  .Lc085(%rip), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2           # 0.85 - b
    vmulsd  .Lten(%rip), %xmm2, %xmm2     # (0.85 - b)/0.10
    vxorpd  %xmm3, %xmm3, %xmm3           # 0.0
    vmaxsd  %xmm3, %xmm2, %xmm2           # clamp low: >= 0
    vminsd  .Lone(%rip), %xmm2, %xmm2     # clamp high: <= 1

    # z = d / (gamma[i] * p[i])
    vmovsd  40(%rcx), %xmm1               # gamma[i]
    vmulsd  32(%rcx), %xmm1, %xmm1        # gamma[i] * p[i]
    vdivsd  %xmm1, %xmm0, %xmm1           # z

    # t2 = (0.75 - z) / 0.50, capped at 1
    vmovsd  .Lc075(%rip), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0           # 0.75 - z
    vaddsd  %xmm0, %xmm0, %xmm0           # (0.75 - z)/0.50
    vminsd  .Lone(%rip), %xmm0, %xmm0     # capped at 1

    # flat = max(t1, t2)  (<= 1 by construction)
    vmaxsd  %xmm2, %xmm0, %xmm0

    # condition: u[i+1] < u[i]
    vmovsd  64(%rcx), %xmm1               # u[i+1]
    vcmpsd  $1, 8(%rcx), %xmm1, %xmm1     # all-ones if u[i+1] < u[i] (LT_OS)
    vblendvpd %xmm1, .Lone1(%rip), %xmm0, %xmm0
                                          # lane 0: mask ? 1.0 : max(t1,t2)
    vmovsd  %xmm0, (%rdx)                 # flat[i]

    add     $8, %rdx                      # next output element
    add     $56, %rcx                     # advance to next cell
    dec     %r8
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff              # |x| mask, lane 0
    .quad 0x7fffffffffffffff              # |x| mask, lane 1
    .align 16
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
