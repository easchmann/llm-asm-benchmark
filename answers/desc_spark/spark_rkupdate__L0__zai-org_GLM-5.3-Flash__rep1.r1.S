# spark_rkupdate - RK-style update of hydrodynamic state cells
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64: n=rdi, s0=rsi, s=rdx, flux=rcx,
#                 dt=xmm0, dx=xmm1, c1=xmm2, c2=xmm3, c3=xmm4,
#                 smalldens=xmm5, smalle=xmm6

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    # r = dt / dx  (kept as scalar in ymm8's low lane, broadcast in upper lanes)
    vdivsd      %xmm1, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm8
    # broadcast multiplier constants
    vbroadcastsd %xmm2, %ymm9
    vbroadcastsd %xmm3, %ymm10
    vbroadcastsd %xmm4, %ymm11
    vbroadcastsd %xmm5, %ymm12
    vbroadcastsd %xmm6, %ymm13
    vmovupd     blendmask(%rip), %ymm14
    vbroadcastsd half(%rip), %ymm15

.Lloop:
    # ---- u0 vector, components 0..3: [a0, a0*a1, a0*a2, a0*a3]
    vmovupd     (%rsi), %ymm0
    vbroadcastsd (%rsi), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm2
    vblendvpd   %ymm14, %ymm2, %ymm1, %ymm3
    vmulpd      %ymm3, %ymm9, %ymm5

    # ---- us vector, components 0..3: [b0, b0*b1, b0*b2, b0*b3]
    vmovupd     (%rdx), %ymm0
    vbroadcastsd (%rdx), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm2
    vblendvpd   %ymm14, %ymm2, %ymm1, %ymm4
    vmulpd      %ymm4, %ymm10, %ymm6
    vaddpd      %ymm5, %ymm6, %ymm6

    # ---- flux difference, components 0..3
    vmovupd     (%rcx), %ymm0
    vmovupd     40(%rcx), %ymm1
    vsubpd      %ymm0, %ymm1, %ymm1
    vmulpd      %ymm1, %ymm8, %ymm7
    vmulpd      %ymm7, %ymm11, %ymm7
    vsubpd      %ymm7, %ymm6, %ymm6

    # ---- component 4 (scalar)
    vmovsd      (%rsi), %xmm0
    vmulsd      32(%rsi), %xmm0, %xmm1
    vmovsd      (%rdx), %xmm3
    vmulsd      32(%rdx), %xmm3, %xmm4
    vmulsd      %xmm9, %xmm1, %xmm1
    vmulsd      %xmm10, %xmm4, %xmm4
    vmovsd      72(%rcx), %xmm2
    vsubsd      32(%rcx), %xmm2, %xmm2
    vmulsd      %xmm8, %xmm2, %xmm2
    vmulsd      %xmm11, %xmm2, %xmm2
    vaddsd      %xmm4, %xmm1, %xmm0
    vsubsd      %xmm2, %xmm0, %xmm7

    # ---- extract u[0..3] to scalar registers
    vextractf128 $0, %ymm6, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm2
    vextractf128 $1, %ymm6, %xmm1
    vunpcklpd   %xmm1, %xmm1, %xmm3
    vunpckhpd   %xmm1, %xmm1, %xmm4

    # ---- rho = max(u[0], smalldens)
    vmaxsd      %xmm12, %xmm0, %xmm5
    # ---- conserved -> primitive (divisions by rho)
    vdivsd      %xmm5, %xmm2, %xmm2
    vdivsd      %xmm5, %xmm3, %xmm3
    vdivsd      %xmm5, %xmm4, %xmm4
    vdivsd      %xmm5, %xmm7, %xmm7
    vmaxsd      %xmm7, %xmm13, %xmm7
    vmovsd      %xmm7, 32(%rdx)

    # ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    vmulsd      %xmm2, %xmm2, %xmm0
    vmulsd      %xmm3, %xmm3, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vmulsd      %xmm4, %xmm4, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vmulsd      %xmm15, %xmm0, %xmm0
    vsubsd      %xmm0, %xmm7, %xmm6
    vmaxsd      %xmm6, %xmm13, %xmm6

    # ---- store cell state
    vmovsd      %xmm5, (%rdx)
    vmovsd      %xmm2, 8(%rdx)
    vmovsd      %xmm3, 16(%rdx)
    vmovsd      %xmm4, 24(%rdx)
    vmovsd      %xmm6, 40(%rdx)

    # ---- advance pointers (6 doubles per cell, 5 doubles per face)
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jnz         .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 32
blendmask:
    .quad   0, -1, -1, -1
half:
    .double 0.5
