    .text
    .globl spark_weno
    .type spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp

.macro WGROUP off
    vmovupd \off(%rsi), %ymm0              # s0
    vmovupd \off+56(%rsi), %ymm1           # s1
    vmovupd \off+112(%rsi), %ymm2          # s2
    vmovupd \off+168(%rsi), %ymm3          # s3
    vmovupd \off+224(%rsi), %ymm4          # s4

    # b1
    vaddpd  %ymm1, %ymm1, %ymm8
    vsubpd  %ymm8, %ymm0, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C13_12(%rip), %ymm8, %ymm8
    vmulpd  C4(%rip), %ymm1, %ymm9
    vsubpd  %ymm9, %ymm0, %ymm9
    vmulpd  C3(%rip), %ymm2, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm5

    # b2
    vaddpd  %ymm2, %ymm2, %ymm8
    vsubpd  %ymm8, %ymm1, %ymm8
    vaddpd  %ymm3, %ymm8, %ymm8
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C13_12(%rip), %ymm8, %ymm8
    vsubpd  %ymm3, %ymm1, %ymm9
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm6

    # b3
    vaddpd  %ymm3, %ymm3, %ymm8
    vsubpd  %ymm8, %ymm2, %ymm8
    vaddpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C13_12(%rip), %ymm8, %ymm8
    vmulpd  C3(%rip), %ymm2, %ymm9
    vmulpd  C4(%rip), %ymm3, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm7

    # tau
    vsubpd  %ymm7, %ymm5, %ymm8
    vandpd  ABSMASK(%rip), %ymm8, %ymm8

    # ck = 1 + tau/(bk+eps)
    vaddpd  EPS(%rip), %ymm5, %ymm5
    vdivpd  %ymm5, %ymm8, %ymm5
    vaddpd  ONE(%rip), %ymm5, %ymm5
    vaddpd  EPS(%rip), %ymm6, %ymm6
    vdivpd  %ymm6, %ymm8, %ymm6
    vaddpd  ONE(%rip), %ymm6, %ymm6
    vaddpd  EPS(%rip), %ymm7, %ymm7
    vdivpd  %ymm7, %ymm8, %ymm7
    vaddpd  ONE(%rip), %ymm7, %ymm7

    # right face weights
    vmulpd  C01(%rip), %ymm5, %ymm8
    vmulpd  C06(%rip), %ymm6, %ymm9
    vmulpd  C03(%rip), %ymm7, %ymm10
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vdivpd  %ymm11, %ymm8, %ymm8
    vdivpd  %ymm11, %ymm9, %ymm9
    vdivpd  %ymm11, %ymm10, %ymm10
    # p1 = (2s0 - 7s1 + 11s2)/6
    vaddpd  %ymm0, %ymm0, %ymm11
    vmulpd  C7(%rip), %ymm1, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  C11(%rip), %ymm2, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vdivpd  C6(%rip), %ymm11, %ymm11
    vmulpd  %ymm11, %ymm8, %ymm8
    # p2 = (-s1 + 5s2 + 2s3)/6
    vmulpd  C5(%rip), %ymm2, %ymm11
    vsubpd  %ymm1, %ymm11, %ymm11
    vaddpd  %ymm3, %ymm3, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vdivpd  C6(%rip), %ymm11, %ymm11
    vmulpd  %ymm11, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    # p3 = (2s2 + 5s3 - s4)/6
    vaddpd  %ymm2, %ymm2, %ymm11
    vmulpd  C5(%rip), %ymm3, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vsubpd  %ymm4, %ymm11, %ymm11
    vdivpd  C6(%rip), %ymm11, %ymm11
    vmulpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8
    # r = f*r + (1-f)*s2
    vmulpd  %ymm14, %ymm2, %ymm13
    vmulpd  %ymm15, %ymm8, %ymm8
    vaddpd  %ymm13, %ymm8, %ymm8

    # left face weights
    vmulpd  C03(%rip), %ymm5, %ymm5
    vmulpd  C06(%rip), %ymm6, %ymm6
    vmulpd  C01(%rip), %ymm7, %ymm7
    vaddpd  %ymm6, %ymm5, %ymm9
    vaddpd  %ymm7, %ymm9, %ymm9
    vdivpd  %ymm9, %ymm5, %ymm5
    vdivpd  %ymm9, %ymm6, %ymm6
    vdivpd  %ymm9, %ymm7, %ymm7
    # lp1 = (-s0 + 5s1 + 2s2)/6
    vmulpd  C5(%rip), %ymm1, %ymm10
    vsubpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm2, %ymm2, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vdivpd  C6(%rip), %ymm10, %ymm10
    vmulpd  %ymm10, %ymm5, %ymm5
    # lp2 = (2s1 + 5s2 - s3)/6
    vaddpd  %ymm1, %ymm1, %ymm10
    vmulpd  C5(%rip), %ymm2, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vsubpd  %ymm3, %ymm10, %ymm10
    vdivpd  C6(%rip), %ymm10, %ymm10
    vmulpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    # lp3 = (11s2 - 7s3 + 2s4)/6
    vmulpd  C11(%rip), %ymm2, %ymm10
    vmulpd  C7(%rip), %ymm3, %ymm11
    vsubpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm4, %ymm4, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vdivpd  C6(%rip), %ymm10, %ymm10
    vmulpd  %ymm10, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    # l = f*l + (1-f)*s2
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm13, %ymm5, %ymm5

    # monotonicity check
    vsubpd  %ymm2, %ymm8, %ymm6
    vsubpd  %ymm5, %ymm2, %ymm7
    vmulpd  %ymm7, %ymm6, %ymm6
    vxorpd  %ymm9, %ymm9, %ymm9
    vcmppd  $2, %ymm9, %ymm6, %ymm6       # (r-s2)*(s2-l) <= 0
    vblendvpd %ymm6, %ymm2, %ymm8, %ymm8
    vblendvpd %ymm6, %ymm2, %ymm5, %ymm5

    vmovupd %ymm8, \off(%r8)
    vmovupd %ymm5, \off(%rcx)
.endm

spark_weno:
    vmovsd  %xmm0, -8(%rsp)               # smalldens (red zone)
    vmovsd  %xmm1, -16(%rsp)              # smallpres
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    vbroadcastsd (%rdx), %ymm15           # f
    vmovapd ONE(%rip), %ymm14
    vsubpd  %ymm15, %ymm14, %ymm14        # 1-f

    WGROUP 0
    WGROUP 24

    # clamps
    vmovsd  (%rcx), %xmm0
    vmaxsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  (%r8), %xmm0
    vmaxsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    vmovsd  32(%rcx), %xmm0
    vmaxsd  -16(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rcx)
    vmovsd  32(%r8), %xmm0
    vmaxsd  -16(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r8)

    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    vzeroupper
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 32
C13_12:  .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
C025:    .double 0.25, 0.25, 0.25, 0.25
C3:      .double 3.0, 3.0, 3.0, 3.0
C4:      .double 4.0, 4.0, 4.0, 4.0
C5:      .double 5.0, 5.0, 5.0, 5.0
C6:      .double 6.0, 6.0, 6.0, 6.0
C7:      .double 7.0, 7.0, 7.0, 7.0
C11:     .double 11.0, 11.0, 11.0, 11.0
C01:     .double 0.1, 0.1, 0.1, 0.1
C03:     .double 0.3, 0.3, 0.3, 0.3
C06:     .double 0.6, 0.6, 0.6, 0.6
ONE:     .double 1.0, 1.0, 1.0, 1.0
EPS:     .double 1e-36, 1e-36, 1e-36, 1e-36
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
