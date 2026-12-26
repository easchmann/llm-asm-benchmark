/*
 * spark_weno -- fifth-order WENO-Z reconstruction of the primitive state
 * to the left and right face of every cell, with flattening and face fixing.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
 * Only scalar SSE2 double precision arithmetic is used; no calls.
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        /* rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
           rcx = qm, r8 = qp                                            */

        subq    $56, %rsp
        movsd   %xmm0, 0(%rsp)              /* smalldens                */
        movsd   %xmm1, 8(%rsp)              /* smallpres                */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdx, %r9                   /* running flat pointer     */
        movq    %rdi, %r10                  /* cells remaining          */

.Lcell:
        movsd   (%r9), %xmm5                /* f  = flat[i]             */
        movsd   C1(%rip), %xmm6
        subsd   %xmm5, %xmm6                /* om = 1 - f               */

        movq    $7, %r11                    /* variables remaining      */

.Lvar:
        movsd   0(%rsi),   %xmm0            /* s0 */
        movsd   56(%rsi),  %xmm1            /* s1 */
        movsd   112(%rsi), %xmm2            /* s2 */
        movsd   168(%rsi), %xmm3            /* s3 */
        movsd   224(%rsi), %xmm4            /* s4 */

        /* ---------- smoothness measure b1 ---------- */
        movapd  %xmm1, %xmm12
        addsd   %xmm1, %xmm12               /* 2 s1            */
        movapd  %xmm0, %xmm8
        subsd   %xmm12, %xmm8               /* s0 - 2 s1       */
        addsd   %xmm2, %xmm8                /* + s2            */
        mulsd   %xmm8, %xmm8
        mulsd   C1312(%rip), %xmm8          /* (13/12) e1^2    */

        movapd  %xmm1, %xmm12
        mulsd   C4(%rip), %xmm12            /* 4 s1            */
        movapd  %xmm0, %xmm13
        subsd   %xmm12, %xmm13              /* s0 - 4 s1       */
        movapd  %xmm2, %xmm12
        mulsd   C3(%rip), %xmm12            /* 3 s2            */
        addsd   %xmm12, %xmm13              /* e2              */
        mulsd   %xmm13, %xmm13
        mulsd   C025(%rip), %xmm13
        addsd   %xmm13, %xmm8               /* b1 -> xmm8      */

        /* ---------- b2 ---------- */
        movapd  %xmm2, %xmm12
        addsd   %xmm2, %xmm12               /* 2 s2            */
        movapd  %xmm1, %xmm9
        subsd   %xmm12, %xmm9               /* s1 - 2 s2       */
        addsd   %xmm3, %xmm9                /* + s3            */
        mulsd   %xmm9, %xmm9
        mulsd   C1312(%rip), %xmm9

        movapd  %xmm1, %xmm13
        subsd   %xmm3, %xmm13               /* s1 - s3         */
        mulsd   %xmm13, %xmm13
        mulsd   C025(%rip), %xmm13
        addsd   %xmm13, %xmm9               /* b2 -> xmm9      */

        /* ---------- b3 ---------- */
        movapd  %xmm3, %xmm12
        addsd   %xmm3, %xmm12               /* 2 s3            */
        movapd  %xmm2, %xmm10
        subsd   %xmm12, %xmm10              /* s2 - 2 s3       */
        addsd   %xmm4, %xmm10               /* + s4            */
        mulsd   %xmm10, %xmm10
        mulsd   C1312(%rip), %xmm10

        movapd  %xmm2, %xmm12
        mulsd   C3(%rip), %xmm12            /* 3 s2            */
        movapd  %xmm3, %xmm13
        mulsd   C4(%rip), %xmm13            /* 4 s3            */
        subsd   %xmm13, %xmm12              /* 3 s2 - 4 s3     */
        addsd   %xmm4, %xmm12               /* + s4            */
        mulsd   %xmm12, %xmm12
        mulsd   C025(%rip), %xmm12
        addsd   %xmm12, %xmm10              /* b3 -> xmm10     */

        /* ---------- tau = |b1 - b3| ---------- */
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   CABS(%rip), %xmm11

        /* ---------- c1, c2, c3 (spilled) ---------- */
        movapd  %xmm8, %xmm12
        addsd   CEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        addsd   C1(%rip), %xmm13
        movsd   %xmm13, 16(%rsp)            /* c1 */

        movapd  %xmm9, %xmm12
        addsd   CEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        addsd   C1(%rip), %xmm13
        movsd   %xmm13, 24(%rsp)            /* c2 */

        movapd  %xmm10, %xmm12
        addsd   CEPS(%rip), %xmm12
        movapd  %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        addsd   C1(%rip), %xmm13
        movsd   %xmm13, 32(%rsp)            /* c3 */

        /* =============== right face =============== */
        movapd  %xmm0, %xmm7
        addsd   %xmm0, %xmm7                /* 2 s0            */
        movapd  %xmm1, %xmm12
        mulsd   C7(%rip), %xmm12            /* 7 s1            */
        subsd   %xmm12, %xmm7               /* 2 s0 - 7 s1     */
        movapd  %xmm2, %xmm12
        mulsd   C11(%rip), %xmm12           /* 11 s2           */
        addsd   %xmm12, %xmm7
        divsd   C6(%rip), %xmm7             /* candidate 1     */

        movsd   CZERO(%rip), %xmm8
        subsd   %xmm1, %xmm8                /* -s1             */
        movapd  %xmm2, %xmm12
        mulsd   C5(%rip), %xmm12            /* 5 s2            */
        addsd   %xmm12, %xmm8               /* -s1 + 5 s2      */
        movapd  %xmm3, %xmm12
        addsd   %xmm3, %xmm12               /* 2 s3            */
        addsd   %xmm12, %xmm8
        divsd   C6(%rip), %xmm8             /* candidate 2     */

        movapd  %xmm2, %xmm9
        addsd   %xmm2, %xmm9                /* 2 s2            */
        movapd  %xmm3, %xmm12
        mulsd   C5(%rip), %xmm12            /* 5 s3            */
        addsd   %xmm12, %xmm9               /* 2 s2 + 5 s3     */
        subsd   %xmm4, %xmm9                /* - s4            */
        divsd   C6(%rip), %xmm9             /* candidate 3     */

        /* weights 0.1 c1, 0.6 c2, 0.3 c3, normalised          */
        movsd   16(%rsp), %xmm10
        mulsd   C01(%rip), %xmm10
        movsd   24(%rsp), %xmm11
        mulsd   C06(%rip), %xmm11
        movsd   32(%rsp), %xmm12
        mulsd   C03(%rip), %xmm12
        movapd  %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13              /* weight sum      */
        divsd   %xmm13, %xmm10
        divsd   %xmm13, %xmm11
        divsd   %xmm13, %xmm12

        mulsd   %xmm10, %xmm7
        mulsd   %xmm11, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm7                /* right value     */

        /* mix with the cell value                          */
        movapd  %xmm2, %xmm15
        mulsd   %xmm6, %xmm15               /* (1-f) * s2      */
        mulsd   %xmm5, %xmm7                /* f * face        */
        addsd   %xmm15, %xmm7               /* right -> xmm7   */

        /* =============== left face ================ */
        movsd   CZERO(%rip), %xmm8
        subsd   %xmm0, %xmm8                /* -s0             */
        movapd  %xmm1, %xmm12
        mulsd   C5(%rip), %xmm12            /* 5 s1            */
        addsd   %xmm12, %xmm8               /* -s0 + 5 s1      */
        movapd  %xmm2, %xmm12
        addsd   %xmm2, %xmm12               /* 2 s2            */
        addsd   %xmm12, %xmm8
        divsd   C6(%rip), %xmm8             /* candidate 1     */

        movapd  %xmm1, %xmm9
        addsd   %xmm1, %xmm9                /* 2 s1            */
        movapd  %xmm2, %xmm12
        mulsd   C5(%rip), %xmm12            /* 5 s2            */
        addsd   %xmm12, %xmm9
        subsd   %xmm3, %xmm9                /* - s3            */
        divsd   C6(%rip), %xmm9             /* candidate 2     */

        movapd  %xmm2, %xmm10
        mulsd   C11(%rip), %xmm10           /* 11 s2           */
        movapd  %xmm3, %xmm12
        mulsd   C7(%rip), %xmm12            /* 7 s3            */
        subsd   %xmm12, %xmm10              /* 11 s2 - 7 s3    */
        movapd  %xmm4, %xmm12
        addsd   %xmm4, %xmm12               /* 2 s4            */
        addsd   %xmm12, %xmm10
        divsd   C6(%rip), %xmm10            /* candidate 3     */

        /* weights 0.3 c1, 0.6 c2, 0.1 c3, normalised          */
        movsd   16(%rsp), %xmm11
        mulsd   C03(%rip), %xmm11
        movsd   24(%rsp), %xmm12
        mulsd   C06(%rip), %xmm12
        movsd   32(%rsp), %xmm13
        mulsd   C01(%rip), %xmm13
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14              /* weight sum      */
        divsd   %xmm14, %xmm11
        divsd   %xmm14, %xmm12
        divsd   %xmm14, %xmm13

        mulsd   %xmm11, %xmm8
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm13, %xmm10
        addsd   %xmm10, %xmm8               /* left value      */

        movapd  %xmm2, %xmm15
        mulsd   %xmm6, %xmm15               /* (1-f) * s2      */
        mulsd   %xmm5, %xmm8                /* f * face        */
        addsd   %xmm15, %xmm8               /* left -> xmm8    */

        /* =============== face fixing =============== */
        movapd  %xmm7, %xmm12
        subsd   %xmm2, %xmm12               /* right - s2      */
        movapd  %xmm2, %xmm13
        subsd   %xmm8, %xmm13               /* s2 - left       */
        mulsd   %xmm12, %xmm13              /* product         */
        ucomisd CZERO(%rip), %xmm13
        ja      .Lnolimit                   /* product > 0     */
        movapd  %xmm2, %xmm8                /* left  = s2      */
        movapd  %xmm2, %xmm7                /* right = s2      */
.Lnolimit:
        movsd   %xmm8, (%rcx)               /* qm              */
        movsd   %xmm7, (%r8)                /* qp              */

        addq    $8, %rsi
        addq    $8, %rcx
        addq    $8, %r8
        subq    $1, %r11
        jnz     .Lvar

        /* density / pressure floors for the finished cell          */
        movsd   -56(%rcx), %xmm0
        maxsd   0(%rsp), %xmm0              /* >= smalldens     */
        movsd   %xmm0, -56(%rcx)
        movsd   -24(%rcx), %xmm0
        maxsd   8(%rsp), %xmm0              /* >= smallpres     */
        movsd   %xmm0, -24(%rcx)

        movsd   -56(%r8), %xmm0
        maxsd   0(%rsp), %xmm0
        movsd   %xmm0, -56(%r8)
        movsd   -24(%r8), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, -24(%r8)

        addq    $8, %r9
        subq    $1, %r10
        jnz     .Lcell

.Ldone:
        addq    $56, %rsp
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
        /* must be 16 byte aligned for andpd */
CABS:   .quad   0x7FFFFFFFFFFFFFFF         /* |.| mask         */
        .align  8
CZERO:  .quad   0x0000000000000000         /* 0.0              */
C1:     .quad   0x3FF0000000000000         /* 1.0              */
C3:     .quad   0x4008000000000000         /* 3.0              */
C4:     .quad   0x4010000000000000         /* 4.0              */
C5:     .quad   0x4014000000000000         /* 5.0              */
C6:     .quad   0x4018000000000000         /* 6.0              */
C7:     .quad   0x401C000000000000         /* 7.0              */
C11:    .quad   0x4026000000000000         /* 11.0             */
C1312:  .quad   0x3FF1555555555555         /* 13/12            */
C025:   .quad   0x3FD0000000000000         /* 0.25             */
C01:    .quad   0x3FB999999999999A         /* 0.1              */
C03:    .quad   0x3FD3333333333333         /* 0.3              */
C06:    .quad   0x3FE3333333333333         /* 0.6              */
CEPS:   .double 1e-36                      /* regulariser      */

        .section .note.GNU-stack,"",@progbits
