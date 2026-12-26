/* spark_weno: WENO5 face reconstruction on primitives.
 *
 * Calling convention (System V AMD64):
 *   rdi  = n                   (long)
 *   rsi  = q                   (7 doubles per cell, cells -2..n+1)
 *   rdx  = flat                (n doubles)
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx  = qm                  (7*n doubles, output)
 *   r8   = qp                  (7*n doubles, output)
 *
 * Layout of cell i (v = variable index):
 *   s0 = q[7*i + v]  ... s4 = q[7*i + 28 + v]
 * so for the current cell a single base pointer covers the whole stencil with
 * displacements 0, 56, 112, 168, 224.
 *
 * Registers inside the variable loop:
 *   xmm0..xmm4 = s0..s4 , xmm15 = flat[i], xmm5..xmm14 = temporaries
 *   The computed constants live at 16..56(%rsp), smalldens/smallpres at
 *   64/72(%rsp) so that no registers are needed to hold them.
 *
 * All floating point operations are performed in exactly the order written in
 * the C source, and divisions are done with divsd, so results are bit
 * identical to the double precision evaluation of the reference code.
 */
        .text
        .align  16
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        subq    $128, %rsp
        movsd   %xmm0, 64(%rsp)             /* smalldens */
        movsd   %xmm1, 72(%rsp)             /* smallpres */

        movsd   .LC13(%rip), %xmm0          /* 13.0/12.0 */
        divsd   .LC12(%rip), %xmm0
        movsd   %xmm0, 16(%rsp)

        movsd   .LC2(%rip), %xmm0           /* 2.0/6.0 */
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 24(%rsp)

        movsd   .LC7(%rip), %xmm0           /* -7.0/6.0 */
        divsd   .LC6(%rip), %xmm0
        movsd   .LC0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%rsp)

        movsd   .LC11(%rip), %xmm0          /* 11.0/6.0 */
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 40(%rsp)

        movsd   .LC1(%rip), %xmm0           /* -1.0/6.0 */
        divsd   .LC6(%rip), %xmm0
        movsd   .LC0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 48(%rsp)

        movsd   .LC5(%rip), %xmm0           /* 5.0/6.0 */
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 56(%rsp)

        testq   %rdi, %rdi
        jle     .Lret

        .align  16
.Lcell:
        movsd   (%rdx), %xmm15              /* f = flat[i] */
        movl    $7, %r9d

        .align  16
.Lvar:
        movsd     0(%rsi), %xmm0            /* s0 */
        movsd    56(%rsi), %xmm1            /* s1 */
        movsd   112(%rsi), %xmm2            /* s2 */
        movsd   168(%rsi), %xmm3            /* s3 */
        movsd   224(%rsi), %xmm4            /* s4 */

        /* ---- b1 = 13/12*t^2 + 0.25*u^2, t = s0-2s1+s2, u = s0-4s1+3s2 ---- */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5                /* 2*s1 */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                /* t */
        addsd   %xmm5, %xmm5                /* 4*s1 */
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   .LC3(%rip), %xmm8
        mulsd   %xmm2, %xmm8                /* 3*s2 */
        addsd   %xmm8, %xmm7                /* u */
        mulsd   %xmm6, %xmm6
        mulsd   16(%rsp), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .LC025(%rip), %xmm7
        addsd   %xmm7, %xmm6                /* b1 */

        /* ---- b2, t = s1-2s2+s3, u = s1-s3 ---- */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5                /* 2*s2 */
        movsd   %xmm1, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm3, %xmm8                /* t */
        movsd   %xmm1, %xmm9
        subsd   %xmm3, %xmm9                /* u */
        mulsd   %xmm8, %xmm8
        mulsd   16(%rsp), %xmm8
        mulsd   %xmm9, %xmm9
        mulsd   .LC025(%rip), %xmm9
        addsd   %xmm9, %xmm8                /* b2 */

        /* ---- b3, t = s2-2s3+s4, u = 3s2-4s3+s4 ---- */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5                /* 2*s3 */
        movsd   %xmm2, %xmm9
        subsd   %xmm5, %xmm9
        addsd   %xmm4, %xmm9                /* t */
        addsd   %xmm5, %xmm5                /* 4*s3 */
        movsd   %xmm2, %xmm10
        mulsd   .LC3(%rip), %xmm10          /* 3*s2 */
        subsd   %xmm5, %xmm10
        addsd   %xmm4, %xmm10              /* u */
        mulsd   %xmm9, %xmm9
        mulsd   16(%rsp), %xmm9
        mulsd   %xmm10, %xmm10
        mulsd   .LC025(%rip), %xmm10
        addsd   %xmm10, %xmm9               /* b3 */

        /* ---- tau = |b1 - b3| ---- */
        movsd   %xmm6, %xmm11
        subsd   %xmm9, %xmm11
        andpd   .LCabs(%rip), %xmm11

        /* ---- b1' = 1 + tau/(b1+eps) ---- */
        movsd   %xmm6, %xmm5
        addsd   .LCeps(%rip), %xmm5
        movsd   %xmm11, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .LC1(%rip), %xmm6

        /* ---- b2' ---- */
        movsd   %xmm8, %xmm5
        addsd   .LCeps(%rip), %xmm5
        movsd   %xmm11, %xmm8
        divsd   %xmm5, %xmm8
        addsd   .LC1(%rip), %xmm8

        /* ---- b3' ---- */
        movsd   %xmm9, %xmm5
        addsd   .LCeps(%rip), %xmm5
        movsd   %xmm11, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .LC1(%rip), %xmm9

        /* ---- up: a1=0.1*b1', a2=0.6*b2', a3=0.3*b3' ---- */
        movsd   %xmm6, %xmm10
        mulsd   .LC01(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   .LC06(%rip), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   .LC03(%rip), %xmm12
        movsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        movsd   .LC1(%rip), %xmm14
        divsd   %xmm13, %xmm14              /* inv */
        mulsd   %xmm14, %xmm10              /* w1 = inv*a1 */
        mulsd   %xmm14, %xmm11              /* w2 = inv*a2 */
        mulsd   %xmm14, %xmm12              /* w3 = inv*a3 */

        /* P1 = 2/6*s0 + -7/6*s1 + 11/6*s2 */
        movsd   24(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   32(%rsp), %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm5
        movsd   40(%rsp), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm5
        mulsd   %xmm10, %xmm5               /* w1*P1 */

        /* P2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
        movsd   48(%rsp), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   56(%rsp), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm7
        movsd   24(%rsp), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm7
        mulsd   %xmm11, %xmm7               /* w2*P2 */
        addsd   %xmm7, %xmm5

        /* P3 = 2/6*s2 + 5/6*s3 + -1/6*s4 */
        movsd   24(%rsp), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   56(%rsp), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm7
        movsd   48(%rsp), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm7
        mulsd   %xmm12, %xmm7               /* w3*P3 */
        addsd   %xmm7, %xmm5                /* up_raw */

        /* up = f*up_raw + (1-f)*s2 */
        movsd   %xmm15, %xmm7
        mulsd   %xmm5, %xmm7
        movsd   .LC1(%rip), %xmm13
        subsd   %xmm15, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm7               /* up */

        /* ---- um: a1=0.3*b1', a2=0.6*b2', a3=0.1*b3' ---- */
        movsd   %xmm6, %xmm10
        mulsd   .LC03(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   .LC06(%rip), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   .LC01(%rip), %xmm12
        movsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        movsd   .LC1(%rip), %xmm14
        divsd   %xmm13, %xmm14              /* inv */
        mulsd   %xmm14, %xmm10              /* w1 */
        mulsd   %xmm14, %xmm11              /* w2 */
        mulsd   %xmm14, %xmm12              /* w3 */

        /* Q1 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
        movsd   48(%rsp), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   56(%rsp), %xmm13
        mulsd   %xmm1, %xmm13
        addsd   %xmm13, %xmm5
        movsd   24(%rsp), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm5
        mulsd   %xmm10, %xmm5               /* w1*Q1 */

        /* Q2 = 2/6*s1 + 5/6*s2 + -1/6*s3 */
        movsd   24(%rsp), %xmm13
        mulsd   %xmm1, %xmm13
        movsd   56(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        movsd   48(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm11, %xmm13              /* w2*Q2 */
        addsd   %xmm13, %xmm5

        /* Q3 = 11/6*s2 + -7/6*s3 + 2/6*s4 */
        movsd   40(%rsp), %xmm13
        mulsd   %xmm2, %xmm13
        movsd   32(%rsp), %xmm14
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm13
        movsd   24(%rsp), %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm12, %xmm13              /* w3*Q3 */
        addsd   %xmm13, %xmm5               /* um_raw */

        /* um = f*um_raw + (1-f)*s2 */
        movsd   %xmm15, %xmm13
        mulsd   %xmm5, %xmm13
        movsd   .LC1(%rip), %xmm14
        subsd   %xmm15, %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13              /* um */

        /* ---- limiter: if ((up-s2)*(s2-um) <= 0) up = um = s2 ---- */
        movsd   %xmm7, %xmm5
        subsd   %xmm2, %xmm5                /* up - s2 */
        movsd   %xmm2, %xmm0
        subsd   %xmm13, %xmm0               /* s2 - um */
        mulsd   %xmm0, %xmm5
        ucomisd .LC0(%rip), %xmm5
        jp      .Lsave                      /* NaN -> no clamping */
        jbe     .Lclamp
.Lsave:
        movsd   %xmm7, (%r8)                /* qp[7*i+v] = up */
        movsd   %xmm13, (%rcx)              /* qm[7*i+v] = um */
        jmp     .Lnext
.Lclamp:
        movsd   %xmm2, (%r8)
        movsd   %xmm2, (%rcx)
.Lnext:
        addq    $8, %rsi
        addq    $8, %rcx
        addq    $8, %r8
        decl    %r9d
        jnz     .Lvar

        /* ---- floors for density and pressure ---- */
        movsd   -56(%rcx), %xmm0            /* qm[DENS] */
        maxsd   64(%rsp), %xmm0
        movsd   %xmm0, -56(%rcx)
        movsd   -24(%rcx), %xmm0            /* qm[PRES] */
        maxsd   72(%rsp), %xmm0
        movsd   %xmm0, -24(%rcx)
        movsd   -56(%r8), %xmm0             /* qp[DENS] */
        maxsd   64(%rsp), %xmm0
        movsd   %xmm0, -56(%r8)
        movsd   -24(%r8), %xmm0             /* qp[PRES] */
        maxsd   72(%rsp), %xmm0
        movsd   %xmm0, -24(%r8)

        addq    $8, %rdx                    /* flat++ */
        decq    %rdi
        jnz     .Lcell

.Lret:
        addq    $128, %rsp
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LCabs: .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC0:   .double 0.0
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC12:  .double 12.0
.LC13:  .double 13.0
.LC025: .double 0.25
.LCeps: .double 1e-36
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6

        .section .note.GNU-stack,"",@progbits
