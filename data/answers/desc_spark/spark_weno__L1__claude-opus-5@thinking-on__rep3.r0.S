/* spark_weno: 5th-order WENO-Z reconstruction with flattening.
 *
 *  void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 *  rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp,
 *  xmm0 = smalldens, xmm1 = smallpres
 *
 *  Vectorized across the 7 variables of a cell (two 4-wide groups:
 *  v = 0..3 and v = 3..6; variable 3 is computed twice, identically).
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

/* ---------------------------------------------------------------------------
 * One 4-lane group.
 *   \o = byte offset of the variable block inside a cell (0 or 24)
 *   \c = byte offset of the clamp vector on the stack (0 or 32)
 *
 * Live:  ymm0..ymm4 = s0..s4,  ymm5..ymm7 = beta/c,  ymm14 = r, ymm15 = l
 * Temps: ymm8..ymm13
 * -------------------------------------------------------------------------*/
.macro  WENOG o, c
        /* ---- stencil: cells i-2 .. i+2 ---- */
        vmovupd \o+0(%rsi),   %ymm0            /* s0 */
        vmovupd \o+56(%rsi),  %ymm1            /* s1 */
        vmovupd \o+112(%rsi), %ymm2            /* s2 */
        vmovupd \o+168(%rsi), %ymm3            /* s3 */
        vmovupd \o+224(%rsi), %ymm4            /* s4 */

        /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
        vmulpd  k2(%rip),    %ymm1, %ymm8
        vsubpd  %ymm8, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  k1312(%rip), %ymm5, %ymm5
        vmulpd  k4(%rip),    %ymm1, %ymm8
        vsubpd  %ymm8, %ymm0, %ymm9
        vmulpd  k3(%rip),    %ymm2, %ymm8
        vaddpd  %ymm8, %ymm9, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  kq(%rip),    %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5

        /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
        vmulpd  k2(%rip),    %ymm2, %ymm8
        vsubpd  %ymm8, %ymm1, %ymm6
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  k1312(%rip), %ymm6, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  kq(%rip),    %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6

        /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
        vmulpd  k2(%rip),    %ymm3, %ymm8
        vsubpd  %ymm8, %ymm2, %ymm7
        vaddpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  k1312(%rip), %ymm7, %ymm7
        vmulpd  k3(%rip),    %ymm2, %ymm9
        vmulpd  k4(%rip),    %ymm3, %ymm8
        vsubpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm4, %ymm9, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  kq(%rip),    %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7

        /* ---- tau = |b1 - b3| ---- */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  kabs(%rip), %ymm8, %ymm8

        /* ---- ck = 1 + tau/(bk + 1e-36) ---- */
        vaddpd  keps(%rip), %ymm5, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm9
        vaddpd  k1(%rip), %ymm9, %ymm5
        vaddpd  keps(%rip), %ymm6, %ymm10
        vdivpd  %ymm10, %ymm8, %ymm10
        vaddpd  k1(%rip), %ymm10, %ymm6
        vaddpd  keps(%rip), %ymm7, %ymm11
        vdivpd  %ymm11, %ymm8, %ymm11
        vaddpd  k1(%rip), %ymm11, %ymm7

        /* ================= right face ================= */
        vmulpd  k01(%rip), %ymm5, %ymm9        /* a1 = 0.1*c1 */
        vmulpd  k06(%rip), %ymm6, %ymm10       /* a2 = 0.6*c2 */
        vmulpd  k03(%rip), %ymm7, %ymm11       /* a3 = 0.3*c3 */
        vaddpd  %ymm10, %ymm9,  %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12         /* sum */
        vdivpd  %ymm12, %ymm9,  %ymm9          /* w1 */
        vdivpd  %ymm12, %ymm10, %ymm10         /* w2 */
        vdivpd  %ymm12, %ymm11, %ymm11         /* w3 */

        /* P1 = (2*s0 - 7*s1 + 11*s2)/6 */
        vmulpd  k2(%rip),  %ymm0, %ymm12
        vmulpd  k7(%rip),  %ymm1, %ymm13
        vsubpd  %ymm13, %ymm12, %ymm12
        vmulpd  k11(%rip), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm9, %ymm14
        /* P2 = (-s1 + 5*s2 + 2*s3)/6 */
        vmulpd  k5(%rip),  %ymm2, %ymm12
        vsubpd  %ymm1, %ymm12, %ymm12
        vmulpd  k2(%rip),  %ymm3, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm10, %ymm12
        vaddpd  %ymm12, %ymm14, %ymm14
        /* P3 = (2*s2 + 5*s3 - s4)/6 */
        vmulpd  k2(%rip),  %ymm2, %ymm12
        vmulpd  k5(%rip),  %ymm3, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vsubpd  %ymm4, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm11, %ymm12
        vaddpd  %ymm12, %ymm14, %ymm14         /* r */

        /* ================= left face ================= */
        vmulpd  k03(%rip), %ymm5, %ymm9        /* a1 = 0.3*c1 */
        vmulpd  k06(%rip), %ymm6, %ymm10       /* a2 = 0.6*c2 */
        vmulpd  k01(%rip), %ymm7, %ymm11       /* a3 = 0.1*c3 */
        vaddpd  %ymm10, %ymm9,  %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12
        vdivpd  %ymm12, %ymm9,  %ymm9
        vdivpd  %ymm12, %ymm10, %ymm10
        vdivpd  %ymm12, %ymm11, %ymm11

        /* Q1 = (-s0 + 5*s1 + 2*s2)/6 */
        vmulpd  k5(%rip),  %ymm1, %ymm12
        vsubpd  %ymm0, %ymm12, %ymm12
        vmulpd  k2(%rip),  %ymm2, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm9, %ymm15
        /* Q2 = (2*s1 + 5*s2 - s3)/6 */
        vmulpd  k2(%rip),  %ymm1, %ymm12
        vmulpd  k5(%rip),  %ymm2, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vsubpd  %ymm3, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm10, %ymm12
        vaddpd  %ymm12, %ymm15, %ymm15
        /* Q3 = (11*s2 - 7*s3 + 2*s4)/6 */
        vmulpd  k11(%rip), %ymm2, %ymm12
        vmulpd  k7(%rip),  %ymm3, %ymm13
        vsubpd  %ymm13, %ymm12, %ymm12
        vmulpd  k2(%rip),  %ymm4, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  k6(%rip),  %ymm12, %ymm12
        vmulpd  %ymm12, %ymm11, %ymm12
        vaddpd  %ymm12, %ymm15, %ymm15         /* l */

        /* ---- flattening: x <- f*x + (1-f)*s2 ---- */
        vbroadcastsd (%rdx), %ymm8              /* f */
        vmovapd k1(%rip), %ymm9
        vsubpd  %ymm8, %ymm9, %ymm9             /* 1 - f */
        vmulpd  %ymm2, %ymm9, %ymm9             /* (1-f)*s2 */
        vmulpd  %ymm8, %ymm14, %ymm14
        vaddpd  %ymm9, %ymm14, %ymm14
        vmulpd  %ymm8, %ymm15, %ymm15
        vaddpd  %ymm9, %ymm15, %ymm15

        /* ---- if (r-s2)*(s2-l) <= 0 : r = l = s2 ---- */
        vsubpd  %ymm2, %ymm14, %ymm10
        vsubpd  %ymm15, %ymm2, %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vcmppd  $2, kzero(%rip), %ymm10, %ymm10
        vblendvpd %ymm10, %ymm2, %ymm14, %ymm14
        vblendvpd %ymm10, %ymm2, %ymm15, %ymm15

        /* ---- floors on density / pressure, then store ---- */
        vmaxpd  \c(%rsp), %ymm14, %ymm14
        vmaxpd  \c(%rsp), %ymm15, %ymm15
        vmovupd %ymm14, \o(%r8)
        vmovupd %ymm15, \o(%rcx)
.endm

spark_weno:
        push    %rbp
        mov     %rsp, %rbp
        and     $-32, %rsp
        sub     $64, %rsp

        test    %rdi, %rdi
        jle     .Lret

        /* clamp vectors:
         *  (%rsp)   = [smalldens, -inf, -inf, -inf]   (vars 0,1,2,3)
         *  32(%rsp) = [-inf, smallpres, -inf, -inf]   (vars 3,4,5,6) */
        vmovapd kninf(%rip), %ymm5
        vmovapd %ymm5, (%rsp)
        vmovapd %ymm5, 32(%rsp)
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 40(%rsp)

        .p2align 4
.Lloop:
        WENOG   0, 0                            /* variables 0..3 */
        WENOG   24, 32                          /* variables 3..6 */

        add     $56, %rsi                       /* q  += 7 doubles */
        add     $56, %rcx                       /* qm += 7 doubles */
        add     $56, %r8                        /* qp += 7 doubles */
        add     $8,  %rdx                       /* flat++ */
        dec     %rdi
        jnz     .Lloop

.Lret:
        vzeroupper
        mov     %rbp, %rsp
        pop     %rbp
        ret
        .size   spark_weno, .-spark_weno

/* --------------------------------------------------------------------- */
        .section .rodata
        .p2align 5
k1312:  .quad   0x3FF1555555555555, 0x3FF1555555555555
        .quad   0x3FF1555555555555, 0x3FF1555555555555   /* 13.0/12.0 */
kq:     .double 0.25, 0.25, 0.25, 0.25
k1:     .double 1.0, 1.0, 1.0, 1.0
k2:     .double 2.0, 2.0, 2.0, 2.0
k3:     .double 3.0, 3.0, 3.0, 3.0
k4:     .double 4.0, 4.0, 4.0, 4.0
k5:     .double 5.0, 5.0, 5.0, 5.0
k6:     .double 6.0, 6.0, 6.0, 6.0
k7:     .double 7.0, 7.0, 7.0, 7.0
k11:    .double 11.0, 11.0, 11.0, 11.0
k01:    .quad   0x3FB999999999999A, 0x3FB999999999999A
        .quad   0x3FB999999999999A, 0x3FB999999999999A   /* 0.1 */
k03:    .quad   0x3FD3333333333333, 0x3FD3333333333333
        .quad   0x3FD3333333333333, 0x3FD3333333333333   /* 0.3 */
k06:    .quad   0x3FE3333333333333, 0x3FE3333333333333
        .quad   0x3FE3333333333333, 0x3FE3333333333333   /* 0.6 */
keps:   .double 1e-36, 1e-36, 1e-36, 1e-36
kzero:  .double 0.0, 0.0, 0.0, 0.0
kabs:   .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
kninf:  .quad   0xFFF0000000000000, 0xFFF0000000000000
        .quad   0xFFF0000000000000, 0xFFF0000000000000   /* -inf */

        .section .note.GNU-stack,"",@progbits
