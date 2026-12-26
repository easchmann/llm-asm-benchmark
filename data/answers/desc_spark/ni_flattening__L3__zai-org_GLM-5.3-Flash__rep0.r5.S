# ni_flattening: compute shock-capturing flattening coefficients.
#
# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# q layout: 7 doubles per cell, cells -2 .. n+1:
#   density(0), x-velocity(1), y-velocity(2), z-velocity(3),
#   pressure(4), gamma(5), internal energy(6)
# Let B = q + 56*(i+2) be the byte address of cell i's first field:
#   p[i-2] = -80(B)   p[i-1] = -24(B)   p[i] = 32(B)
#   p[i+1] = 88(B)    p[i+2] = 144(B)
#   u[i]   = 8(B)     u[i+1] = 64(B)    gamma[i] = 40(B)
#
# For each i (0 <= i < n):
#   d  = |p[i+1] - p[i-1]|
#   b  = d / max(|p[i+2] - p[i-2]|, 1e-99)
#   z  = d / (gamma[i] * p[i])
#   t1 = clamp((0.85 - b)/0.10, 0, 1)
#   t2 = min((0.75 - z)/0.50, 1)
#   t  = min(1, max(t1, t2))
#   flat[i] = (u[i+1] < u[i]) ? t : 1.0
#
# vblendvpd operand order in AT&T syntax is:
#   vblendvpd mask, src2, src1, dst   ->  dst = mask_set ? src2 : src1

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    mov     %rdi, %r8                     # r8 = n (loop counter)
    test    %r8, %r8
    je      .Ldone                        # safety (n >= 1 per spec)
    lea     112(%rsi), %rcx               # %rcx = base of cell i (starts at cell 0)
    vmovsd  .Lone(%rip), %xmm5            # constant 1.0 in a register

.Lloop:
    # d = |p[i+1] - p[i-1]|
    vmovsd  88(%rcx), %xmm0               # p[i+1]
    vsubsd  -24(%rcx), %xmm0, %xmm0       # p[i+1] - p[i-1]
    vandpd  .Labs(%rip), %xmm0, %xmm0     # |d|

    # b = d / max(|p[i+2] - p[i-2]|, 1e-99)
    vmovsd  144(%rcx), %xmm1              # p[i+2]
    vsubsd  -80(%rcx), %xmm1, %xmm1       # p[i+2] - p[i-2]
    vandpd  .Labs(%rip), %xmm1, %xmm1     # absolute value
    vmaxsd  .Leps(%rip), %xmm1, %xmm1     # floor denominator at 1e-99
    vdivsd  %xmm1, %xmm0, %xmm2           # b = d / denom

    # z = d / (gamma[i] * p[i])
    vmovsd  40(%rcx), %xmm3               # gamma[i]
    vmulsd  32(%rcx), %xmm3, %xmm3        # gamma[i] * p[i]
    vdivsd  %xmm3, %xmm0, %xmm3           # z = d / (gamma*p)

    # t1 = clamp((0.85 - b) / 0.10, 0, 1)
    vmovsd  .Lc085(%rip), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1           # 0.85 - b
    vdivsd  .Lp10(%rip), %xmm1, %xmm1     # (0.85 - b) / 0.10
    vxorpd  %xmm2, %xmm2, %xmm2           # 0.0
    vmaxsd  %xmm2, %xmm1, %xmm1           # clamp low: >= 0
    vminsd  %xmm5, %xmm1, %xmm1           # clamp high: <= 1

    # t2 = (0.75 - z) / 0.50, capped at 1
    vmovsd  .Lc075(%rip), %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2           # 0.75 - z
    vdivsd  .Lp50(%rip), %xmm2, %xmm2     # (0.75 - z) / 0.50
    vminsd  %xmm5, %xmm2, %xmm2           # capped at 1

    # t = larger of t1 and t2, finally capped at 1
    vmaxsd  %xmm1, %xmm2, %xmm2           # max(t1, t2)
    vminsd  %xmm5, %xmm2, %xmm2           # cap at 1

    # select: flat[i] = (u[i+1] < u[i]) ? t : 1.0
    vmovsd  64(%rcx), %xmm4               # u[i+1]
    vcmpsd  $1, 8(%rcx), %xmm4, %xmm4     # all-ones in lane 0 if u[i+1] < u[i]
    vblendvpd %xmm4, %xmm2, %xmm5, %xmm2  # mask (xmm4) set  -> xmm2 = xmm2 (t)
                                          # mask clear       -> xmm2 = xmm5 (1.0)
    vmovsd  %xmm2, (%rdx)                 # flat[i]

    add     $8, %rdx                      # next output element
    add     $56, %rcx                     # advance cell base by one cell
    dec     %r8
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff              # |x| mask, lane 0
    .quad 0x7fffffffffffffff              # |x| mask, lane 1
    .align 8
.Leps:
    .double 1e-99
.Lp10:
    .double 0.10
.Lp50:
    .double 0.50
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lone:
    .double 1.0
