/* spark_weno: 5-point WENO-Z reconstruction, AVX (no FMA, no AVX-512)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *   n   -> %rdi
 *   q   -> %rsi
 *   flat-> %rdx
 *   smalldens -> %xmm0
 *   smallpres -> %xmm1
 *   qm  -> %rcx
 *   qp  -> %r8
 *
 * Vectorized across the 7 variables of a cell: two 4-wide passes,
 * variables 0..3 and 3..6 (lane for v=3 is computed twice, identically).
 */

        .section .rodata
        .p2align 5
ctwo:     .double 2.0, 2.0, 2.0, 2.0
cthree:   .double 3.0, 3.0, 3.0, 3.0
cfour:    .double 4.0, 4.0, 4.0, 4.0
cfive:    .double 5.0, 5.0, 5.0, 5.0
csix:     .double 6.0, 6.0, 6.0, 6.0
cseven:   .double 7.0, 7.0, 7.0, 7.0
celeven:  .double 11.0, 11.0, 11.0, 11.0
c1312:    .double 1.0833333333333333333333333333, 1.0833333333333333333333333333, 1.0833333333333333333333333333, 1.0833333333333333333333333333
cquarter: .double 0.25, 0.25, 0.25, 0.25
cone:     .double 1.0, 1.0, 1.0, 1.0
ceps:     .double 1e-36, 1e-36, 1e-36, 1e-36
cp1:      .double 0.1, 0.1, 0.1, 0.1
cp6:      .double 0.6, 0.6, 0.6, 0.6
cp3:      .double 0.3, 0.3, 0.3, 0.3
cabs:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff
          .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .text

/* ------------------------------------------------------------------ *
 * One 4-wide chunk.  \off = byte offset of the first variable inside  *
 * a cell row (0 for v=0..3, 24 for v=3..6).                           *
 *   %r9  = &q[7*i]    (stencil base = cell i-2, variable 0)           *
 *   %r10 = &qm[7*i]                                                   *
 *   %r11 = &qp[7*i]                                                   *
 *   %ymm15 = flat[i] broadcast                                        *
 * ------------------------------------------------------------------ */
        .macro WENO_CHUNK off
        /* s0..s4 = cells i-2 .. i+2 */
        vmovupd \off+0(%r9),   %ymm0
        vmovupd \off+56(%r9),  %ymm1
        vmovupd \off+112(%r9), %ymm2
        vmovupd \off+168(%r9), %ymm3
        vmovupd \off+224(%r9), %ymm4

        /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
        vaddpd  %ymm1, %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm5             /* s0 - 2*s1        */
        vaddpd  %ymm2, %ymm5, %ymm5             /* A                */
        vmulpd  cfour(%rip),  %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm6             /* s0 - 4*s1        */
        vmulpd  cthree(%rip), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6             /* B                */
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  c1312(%rip), %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  cquarter(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5             /* b1 -> ymm5       */

        /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
        vaddpd  %ymm2, %ymm2, %ymm6
        vsubpd  %ymm6, %ymm1, %ymm6             /* s1 - 2*s2        */
        vaddpd  %ymm3, %ymm6, %ymm6             /* C                */
        vsubpd  %ymm3, %ymm1, %ymm7             /* D = s1 - s3      */
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  c1312(%rip), %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  cquarter(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6             /* b2 -> ymm6       */

        /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
        vaddpd  %ymm3, %ymm3, %ymm7
        vsubpd  %ymm7, %ymm2, %ymm7             /* s2 - 2*s3        */
        vaddpd  %ymm4, %ymm7, %ymm7             /* E                */
        vmulpd  cthree(%rip), %ymm2, %ymm8
        vmulpd  cfour(%rip),  %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8             /* 3*s2 - 4*s3      */
        vaddpd  %ymm4, %ymm8, %ymm8             /* F                */
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  c1312(%rip), %ymm7, %ymm7
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  cquarter(%rip), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7             /* b3 -> ymm7       */

        /* ---- tau = |b1 - b3| ---- */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  cabs(%rip), %ymm8, %ymm8        /* tau -> ymm8      */

        /* ---- ck = 1 + tau/(bk + 1e-36) ---- */
        vaddpd  ceps(%rip), %ymm5, %ymm5
        vdivpd  %ymm5, %ymm8, %ymm5
        vaddpd  cone(%rip), %ymm5, %ymm5        /* c1 -> ymm5       */
        vaddpd  ceps(%rip), %ymm6, %ymm6
        vdivpd  %ymm6, %ymm8, %ymm6
        vaddpd  cone(%rip), %ymm6, %ymm6        /* c2 -> ymm6       */
        vaddpd  ceps(%rip), %ymm7, %ymm7
        vdivpd  %ymm7, %ymm8, %ymm7
        vaddpd  cone(%rip), %ymm7, %ymm7        /* c3 -> ymm7       */

        /* ================= right face ================= */
        vmulpd  cp1(%rip), %ymm5, %ymm8         /* a1 = 0.1*c1      */
        vmulpd  cp6(%rip), %ymm6, %ymm9         /* a2 = 0.6*c2      */
        vmulpd  cp3(%rip), %ymm7, %ymm10        /* a3 = 0.3*c3      */
        vaddpd  %ymm9,  %ymm8,  %ymm11
        vaddpd  %ymm10, %ymm11, %ymm11          /* sum              */
        vdivpd  %ymm11, %ymm8,  %ymm8           /* w1               */
        vdivpd  %ymm11, %ymm9,  %ymm9           /* w2               */
        vdivpd  %ymm11, %ymm10, %ymm10          /* w3               */

        /* P1r = 2*s0 - 7*s1 + 11*s2 */
        vmulpd  ctwo(%rip),    %ymm0, %ymm11
        vmulpd  cseven(%rip),  %ymm1, %ymm12
        vsubpd  %ymm12, %ymm11, %ymm11
        vmulpd  celeven(%rip), %ymm2, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vmulpd  %ymm8,  %ymm11, %ymm11
        /* P2r = -s1 + 5*s2 + 2*s3 */
        vmulpd  cfive(%rip), %ymm2, %ymm12
        vsubpd  %ymm1, %ymm12, %ymm12
        vaddpd  %ymm3, %ymm3,  %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vmulpd  %ymm9,  %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        /* P3r = 2*s2 + 5*s3 - s4 */
        vaddpd  %ymm2, %ymm2, %ymm12
        vmulpd  cfive(%rip), %ymm3, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vsubpd  %ymm4,  %ymm12, %ymm12
        vmulpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  csix(%rip), %ymm11, %ymm11      /* r -> ymm11       */

        /* ================= left face ================= */
        vmulpd  cp3(%rip), %ymm5, %ymm8         /* a1 = 0.3*c1      */
        vmulpd  cp6(%rip), %ymm6, %ymm9         /* a2 = 0.6*c2      */
        vmulpd  cp1(%rip), %ymm7, %ymm10        /* a3 = 0.1*c3      */
        vaddpd  %ymm9,  %ymm8,  %ymm12
        vaddpd  %ymm10, %ymm12, %ymm12          /* sum              */
        vdivpd  %ymm12, %ymm8,  %ymm8           /* w1               */
        vdivpd  %ymm12, %ymm9,  %ymm9           /* w2               */
        vdivpd  %ymm12, %ymm10, %ymm10          /* w3               */

        /* P1l = -s0 + 5*s1 + 2*s2 */
        vmulpd  cfive(%rip), %ymm1, %ymm13
        vsubpd  %ymm0,  %ymm13, %ymm13
        vaddpd  %ymm2,  %ymm2,  %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmulpd  %ymm8,  %ymm13, %ymm13
        /* P2l = 2*s1 + 5*s2 - s3 */
        vaddpd  %ymm1, %ymm1, %ymm14
        vmulpd  cfive(%rip), %ymm2, %ymm5
        vaddpd  %ymm5,  %ymm14, %ymm14
        vsubpd  %ymm3,  %ymm14, %ymm14
        vmulpd  %ymm9,  %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        /* P3l = 11*s2 - 7*s3 + 2*s4 */
        vmulpd  celeven(%rip), %ymm2, %ymm14
        vmulpd  cseven(%rip),  %ymm3, %ymm5
        vsubpd  %ymm5,  %ymm14, %ymm14
        vaddpd  %ymm4,  %ymm4,  %ymm5
        vaddpd  %ymm5,  %ymm14, %ymm14
        vmulpd  %ymm10, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vdivpd  csix(%rip), %ymm13, %ymm13      /* l -> ymm13       */

        /* ---- flattening: x = f*x + (1-f)*s2 ---- */
        vmovupd cone(%rip), %ymm5
        vsubpd  %ymm15, %ymm5, %ymm5            /* 1 - f            */
        vmulpd  %ymm2,  %ymm5, %ymm6            /* (1-f)*s2         */
        vmulpd  %ymm15, %ymm11, %ymm11
        vaddpd  %ymm6,  %ymm11, %ymm11          /* r                */
        vmulpd  %ymm15, %ymm13, %ymm13
        vaddpd  %ymm6,  %ymm13, %ymm13          /* l                */

        /* ---- if (r-s2)*(s2-l) <= 0 then r = l = s2 ---- */
        vsubpd  %ymm2,  %ymm11, %ymm7           /* r - s2           */
        vsubpd  %ymm13, %ymm2,  %ymm8           /* s2 - l           */
        vmulpd  %ymm8,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vcmppd  $18, %ymm8, %ymm7, %ymm7        /* prod <= 0 (LE_OQ)*/
        vblendvpd %ymm7, %ymm2, %ymm11, %ymm11
        vblendvpd %ymm7, %ymm2, %ymm13, %ymm13

        vmovupd %ymm11, \off(%r11)              /* qp               */
        vmovupd %ymm13, \off(%r10)              /* qm               */
        .endm

        .globl spark_weno
        .type  spark_weno, @function
spark_weno:
        test    %rdi, %rdi
        jle     .Ldone

        /* stash the floors in the red zone (leaf function) */
        vmovsd  %xmm0, -8(%rsp)                 /* smalldens        */
        vmovsd  %xmm1, -16(%rsp)                /* smallpres        */

        movq    %rsi, %r9                       /* &q[7*0]          */
        movq    %rcx, %r10                      /* &qm[0]           */
        movq    %r8,  %r11                      /* &qp[0]           */

        .p2align 4
.Lloop:
        vbroadcastsd (%rdx), %ymm15             /* f = flat[i]      */

        WENO_CHUNK 0                            /* v = 0..3         */
        WENO_CHUNK 24                           /* v = 3..6         */

        /* ---- floors: density (v=0), pressure (v=4) ---- */
        vmovsd  -8(%rsp),  %xmm0
        vmovsd  -16(%rsp), %xmm1

        vmovsd  (%r10), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
        vmovsd  32(%r10), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r10)

        vmovsd  (%r11), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)
        vmovsd  32(%r11), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r11)

        addq    $8,  %rdx
        addq    $56, %r9
        addq    $56, %r10
        addq    $56, %r11
        decq    %rdi
        jne     .Lloop

        vzeroupper
.Ldone:
        ret
        .size spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
