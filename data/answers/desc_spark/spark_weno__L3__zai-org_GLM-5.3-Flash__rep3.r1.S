/* ---------------------------------------------------------------------
   spark_weno — 5th-order WENO-Z face reconstruction, AVX2 vectorized.

   The 7 variables of each cell are processed as two vector batches:
     batch A: variables 0..3 (full 4-lane ymm ops)
     batch B: variables 4..6 (lane 3 masked off with vmaskmov/blend)

   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   SysV: n=%rdi, q=%rsi, flat=%rdx, smalldens=%xmm0, smallpres=%xmm1,
         qm=%rcx, qp=%r8

   Register setup in the loop:
     %rbx = &q[7*(i+2)]      (cell i, var 0)
     %r10 = &qm[7*i]   %r11 = &qp[7*i]   %rdx = &flat[i]   %rcx = counter
   Within a cell, variable v of cell i sits at base+8v; the neighbour
   value s_k (cell i-2+k) variable v sits at q + 56*(i+2) + 56*(k-2) + 8v,
   i.e. at s0base + 56*k where s0base = %rbx - 112.
--------------------------------------------------------------------- */
    .text
    .globl spark_weno
    .type  spark_weno, @function

    .section .rodata
    .balign 32
LC2:    .double 2.0, 2.0, 2.0, 2.0
    .balign 32
LC3:    .double 3.0, 3.0, 3.0, 3.0
    .balign 32
LC4:    .double 4.0, 4.0, 4.0, 4.0
    .balign 32
LC5:    .double 5.0, 5.0, 5.0, 5.0
    .balign 32
LC6:    .double 6.0, 6.0, 6.0, 6.0
    .balign 32
LC7:    .double 7.0, 7.0, 7.0, 7.0
    .balign 32
LC11:   .double 11.0, 11.0, 11.0, 11.0
    .balign 32
LC1312: .quad 0x3ff1555555555555        /* 13/12 */
        .quad 0x3ff1555555555555
        .quad 0x3ff1555555555555
        .quad 0x3ff1555555555555
    .balign 32
LC025:  .double 0.25, 0.25, 0.25, 0.25
    .balign 32
LCONE:  .double 1.0, 1.0, 1.0, 1.0
    .balign 32
LCEPS:  .double 1e-36, 1e-36, 1e-36, 1e-36
    .balign 32
LC01:   .double 0.1, 0.1, 0.1, 0.1
    .balign 32
LC06:   .double 0.6, 0.6, 0.6, 0.6
    .balign 32
LC03:   .double 0.3, 0.3, 0.3, 0.3
    .balign 32
LCABS:  .quad 0x7fffffffffffffff       /* |x| mask */
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
    .balign 32
LCM3:   .quad -1, -1, -1, 0            /* lanes 0..2 active, lane 3 masked */

/* RECON off — reconstruct 4 consecutive variables of the current cell.
   off = 0 : variables v=0..3, plain unaligned loads/stores.
   off = 32: variables v=4..6, lane 3 masked.
   bases: %rbx = &q[7*(i+2)], %r10 = &qm[7i], %r11 = &qp[7i], %rdx = &flat[i]
   Result: ymm5 = qm value, ymm8 = qp value. */
    .macro RECON off
    leaq       (\off-112)(%rbx), %r9
.if \off
    vmovdqu    LCM3(%rip), %ymm13
    vmovupd    0(%r9), %ymm0
    vmovupd    56(%r9), %ymm1
    vmovupd    112(%r9), %ymm2
    vmovupd    168(%r9), %ymm3
    vmaskmovpd 224(%r9), %ymm13, %ymm4
.else
    vmovupd    0(%r9), %ymm0
    vmovupd    56(%r9), %ymm1
    vmovupd    112(%r9), %ymm2
    vmovupd    168(%r9), %ymm3
    vmovupd    224(%r9), %ymm4
.endif
    /* ymm0..ymm4 = s0..s4 */

    /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2  -> ymm8 */
    vaddpd     %ymm1, %ymm1, %ymm5
    vsubpd     %ymm5, %ymm0, %ymm5
    vaddpd     %ymm2, %ymm5, %ymm5
    vmulpd     LC4(%rip), %ymm1, %ymm6
    vsubpd     %ymm6, %ymm0, %ymm6
    vmulpd     LC3(%rip), %ymm2, %ymm7
    vaddpd     %ymm7, %ymm6, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm5
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     LC1312(%rip), %ymm5, %ymm5
    vmulpd     LC025(%rip), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm5, %ymm8

    /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2  -> ymm9 */
    vaddpd     %ymm2, %ymm2, %ymm5
    vsubpd     %ymm5, %ymm1, %ymm5
    vaddpd     %ymm3, %ymm5, %ymm5
    vsubpd     %ymm3, %ymm1, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm5
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     LC1312(%rip), %ymm5, %ymm5
    vmulpd     LC025(%rip), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm5, %ymm9

    /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2  -> ymm10 */
    vaddpd     %ymm3, %ymm3, %ymm5
    vsubpd     %ymm5, %ymm2, %ymm5
    vaddpd     %ymm4, %ymm5, %ymm5
    vmulpd     LC3(%rip), %ymm2, %ymm6
    vmulpd     LC4(%rip), %ymm3, %ymm7
    vsubpd     %ymm7, %ymm6, %ymm6
    vaddpd     %ymm4, %ymm6, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm5
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     LC1312(%rip), %ymm5, %ymm5
    vmulpd     LC025(%rip), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm5, %ymm10

    /* tau = |b1 - b3| */
    vsubpd     %ymm10, %ymm8, %ymm7
    vandpd     LCABS(%rip), %ymm7, %ymm7

    /* c_k = 1 + tau / (b_k + 1e-36) */
    vaddpd     LCEPS(%rip), %ymm8, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm12
    vaddpd     LCONE(%rip), %ymm12, %ymm12   /* c1 */
    vaddpd     LCEPS(%rip), %ymm9, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm13
    vaddpd     LCONE(%rip), %ymm13, %ymm13   /* c2 */
    vaddpd     LCEPS(%rip), %ymm10, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm14
    vaddpd     LCONE(%rip), %ymm14, %ymm14   /* c3 */

    /* ---------------- right face ----------------
       weights 0.1c1, 0.6c2, 0.3c3 */
    vmulpd     LC01(%rip), %ymm12, %ymm5     /* w1 */
    vmulpd     LC06(%rip), %ymm13, %ymm6     /* w2 */
    vmulpd     LC03(%rip), %ymm14, %ymm7     /* w3 */
    vaddpd     %ymm6, %ymm5, %ymm8
    vaddpd     %ymm7, %ymm8, %ymm8           /* denR */

    vmulpd     LC2(%rip), %ymm0, %ymm9       /* candid.: (2s0-7s1+11s2)/6 */
    vmulpd     LC7(%rip), %ymm1, %ymm10
    vsubpd     %ymm10, %ymm9, %ymm9
    vmulpd     LC11(%rip), %ymm2, %ymm10
    vaddpd     %ymm10, %ymm9, %ymm9
    vdivpd     LC6(%rip), %ymm9, %ymm9
    vmulpd     %ymm5, %ymm9, %ymm15          /* numR += w1*cand1 */

    vmulpd     LC5(%rip), %ymm2, %ymm9       /* (-s1+5s2+2s3)/6 */
    vmulpd     LC2(%rip), %ymm3, %ymm10
    vaddpd     %ymm10, %ymm9, %ymm9
    vsubpd     %ymm1, %ymm9, %ymm9
    vdivpd     LC6(%rip), %ymm9, %ymm9
    vmulpd     %ymm6, %ymm9, %ymm10
    vaddpd     %ymm10, %ymm15, %ymm15

    vmulpd     LC2(%rip), %ymm2, %ymm9       /* (2s2+5s3-s4)/6 */
    vmulpd     LC5(%rip), %ymm3, %ymm10
    vaddpd     %ymm10, %ymm9, %ymm9
    vsubpd     %ymm4, %ymm9, %ymm9
    vdivpd     LC6(%rip), %ymm9, %ymm9
    vmulpd     %ymm7, %ymm9, %ymm10
    vaddpd     %ymm10, %ymm15, %ymm15

    vdivpd     %ymm8, %ymm15, %ymm15         /* qR (unmixed) */

    /* ---------------- left face ----------------
       weights 0.3c1, 0.6c2, 0.1c3 */
    vmulpd     LC03(%rip), %ymm12, %ymm5     /* u1 */
    /* ymm6 still holds 0.6*c2 (same weight as right face) */
    vmulpd     LC01(%rip), %ymm14, %ymm7     /* u3 */
    vaddpd     %ymm6, %ymm5, %ymm12
    vaddpd     %ymm7, %ymm12, %ymm12         /* denL */

    vmulpd     LC5(%rip), %ymm1, %ymm8       /* (-s0+5s1+2s2)/6 */
    vmulpd     LC2(%rip), %ymm2, %ymm9
    vaddpd     %ymm9, %ymm8, %ymm8
    vsubpd     %ymm0, %ymm8, %ymm8
    vdivpd     LC6(%rip), %ymm8, %ymm8
    vmulpd     %ymm5, %ymm8, %ymm13          /* numL += u1*cand1 */

    vmulpd     LC2(%rip), %ymm1, %ymm9       /* (2s1+5s2-s3)/6 */
    vmulpd     LC5(%rip), %ymm2, %ymm10
    vaddpd     %ymm10, %ymm9, %ymm9
    vsubpd     %ymm3, %ymm9, %ymm9
    vdivpd     LC6(%rip), %ymm9, %ymm9
    vmulpd     %ymm6, %ymm9, %ymm10
    vaddpd     %ymm10, %ymm13, %ymm13

    vmulpd     LC11(%rip), %ymm2, %ymm9      /* (11s2-7s3+2s4)/6 */
    vmulpd     LC7(%rip), %ymm3, %ymm10
    vsubpd     %ymm10, %ymm9, %ymm9
    vmulpd     LC2(%rip), %ymm4, %ymm10
    vaddpd     %ymm10, %ymm9, %ymm9
    vdivpd     LC6(%rip), %ymm9, %ymm9
    vmulpd     %ymm7, %ymm9, %ymm10
    vaddpd     %ymm10, %ymm13, %ymm13

    vdivpd     %ymm12, %ymm13, %ymm13        /* qL (unmixed) */

    /* flatten: face' = s2 + f*(face - s2)
       GB check: (R'-s2)*(s2-L') = f^2 * (R-s2)*(s2-L), same sign  */
    vbroadcastsd (%rdx), %ymm11               /* f = flat[i] */
    vsubpd     %ymm2, %ymm15, %ymm15          /* dR = qR - s2 */
    vsubpd     %ymm13, %ymm2, %ymm5           /* dL = s2 - qL */
    vmulpd     %ymm11, %ymm15, %ymm15         /* f*dR */
    vmulpd     %ymm11, %ymm5, %ymm5           /* f*dL */
    vmulpd     %ymm5, %ymm15, %ymm8           /* t = (f dR)*(f dL) */
    vaddpd     %ymm2, %ymm15, %ymm15          /* qR mixed */
    vsubpd     %ymm5, %ymm2, %ymm13           /* qL mixed */
    vpxor      %ymm9, %ymm9, %ymm9
    vcmppd     $2, %ymm9, %ymm8, %ymm10       /* mask = (t <= 0) */
    vblendvpd  %ymm10, %ymm2, %ymm15, %ymm8   /* qp value */
    vblendvpd  %ymm10, %ymm2, %ymm13, %ymm5   /* qm value */

.if \off
    vmovdqu    LCM3(%rip), %ymm0
    vmaskmovpd %ymm5, %ymm0, 0(%r10)
    vmaskmovpd %ymm8, %ymm0, 0(%r11)
.else
    vmovupd    %ymm5, 0(%r10)
    vmovupd    %ymm8, 0(%r11)
.endif
    .endm

spark_weno:
    /* n=%rdi  q=%rsi  flat=%rdx  smalldens=%xmm0  smallpres=%xmm1
       qm=%rcx  qp=%r8 */
    pushq      %rbx
    subq       $32, %rsp
    vmovsd     %xmm0, 0(%rsp)               /* smalldens */
    vmovsd     %xmm1, 8(%rsp)               /* smallpres */
    movq       %rcx, %r10                   /* &qm[7i]   */
    movq       %r8,  %r11                   /* &qp[7i]   */
    leaq       112(%rsi), %rbx              /* &q[7*(i+2)], i=0 */
    movq       %rdi, %rcx                   /* cell counter */

.Lloop:
    RECON 0                                 /* variables 0..3 */
    RECON 32                                /* variables 4..6 */

    /* density floor (var 0, byte 0) and pressure floor (var 4, byte 32) */
    movsd      0(%r10), %xmm0
    maxsd      0(%rsp), %xmm0
    movsd      %xmm0, 0(%r10)
    movsd      0(%r11), %xmm0
    maxsd      0(%rsp), %xmm0
    movsd      %xmm0, 0(%r11)
    movsd      32(%r10), %xmm0
    maxsd      8(%rsp), %xmm0
    movsd      %xmm0, 32(%r10)
    movsd      32(%r11), %xmm0
    maxsd      8(%rsp), %xmm0
    movsd      %xmm0, 32(%r11)

    addq       $56, %rbx
    addq       $56, %r10
    addq       $56, %r11
    addq       $8, %rdx
    decq       %rcx
    jne        .Lloop

    vzeroupper
    addq       $32, %rsp
    popq       %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .note.GNU-stack, "", @progbits
