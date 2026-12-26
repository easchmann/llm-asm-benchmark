/*  spark_weno -- fifth-order WENO-Z face reconstruction of 7 variables

    void spark_weno(long n, const double *q, const double *flat,
                    double smalldens, double smallpres,
                    double *qm, double *qp);

    x86-64 Linux, System V ABI, GNU assembler (AT&T syntax), SSE2.
    No external calls are made.

    q   : (n+4)*7 doubles, cells -2 .. n+1, value v of cell j is q[7*(j+2)+v]
    flat: n doubles, flat[i] for cell i
    qm  : n*7 doubles, qm[7*i+v] = value v of cell i at its left  face
    qp  : n*7 doubles, qp[7*i+v] = value v of cell i at its right face

    registers inside the loops
        r9   = q  + 56*i          (base of cell i-2 for the current cell)
        r10  = qm + 56*i
        r11  = qp + 56*i
        rdx  = &flat[i]
        xmm15= flat[i]
        rax  = q  + 56*i + 8*v    (base of cell i-2 for the current variable)
        r12  = qm + 56*i + 8*v
        r13  = qp + 56*i + 8*v
        xmm8 = s0, xmm9 = s1, xmm10 = s2, xmm11 = s3, xmm12 = s4
*/

        .text
        .p2align 4,,15
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        pushq   %r12
        pushq   %r13
        subq    $24, %rsp
        movsd   %xmm0, 0(%rsp)          /* smalldens */
        movsd   %xmm1, 8(%rsp)          /* smallpres */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %r9               /* q   + 56*i */
        movq    %rcx, %r10              /* qm  + 56*i */
        movq    %r8,  %r11              /* qp  + 56*i */

        .p2align 4
.Lcell:
        movsd   (%rdx), %xmm15          /* flat[i] */

        movq    %r9,  %rax
        movq    %r10, %r12
        movq    %r11, %r13
        movl    $7, %ecx                /* 7 variables */

        .p2align 4
.Lvar:
        /* ---------- load the five stencils, variable v ---------------- */
        movsd   (%rax), %xmm8           /* s0 */
        movsd   56(%rax), %xmm9         /* s1 */
        movsd   112(%rax), %xmm10       /* s2 */
        movsd   168(%rax), %xmm11       /* s3 */
        movsd   224(%rax), %xmm12       /* s4 */

        /* ---------- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
        movsd   %xmm9, %xmm0
        addsd   %xmm0, %xmm0            /* 2 s1 */
        movsd   %xmm8, %xmm1
        subsd   %xmm0, %xmm1            /* s0 - 2 s1 */
        addsd   %xmm10, %xmm1           /* t0 = s0 - 2 s1 + s2 */
        mulsd   %xmm1, %xmm1
        mulsd   .LC1312(%rip), %xmm1    /* 13/12 t0^2 */

        movsd   %xmm9, %xmm0
        addsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm0            /* 4 s1 */
        movsd   %xmm8, %xmm2
        subsd   %xmm0, %xmm2            /* s0 - 4 s1 */
        movsd   %xmm10, %xmm0
        addsd   %xmm10, %xmm0
        addsd   %xmm10, %xmm0           /* 3 s2 */
        addsd   %xmm0, %xmm2            /* u0 = s0 - 4 s1 + 3 s2 */
        mulsd   %xmm2, %xmm2
        mulsd   .LC14(%rip), %xmm2
        addsd   %xmm2, %xmm1            /* b1 -> xmm1 */

        /* ---------- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 --------- */
        movsd   %xmm10, %xmm0
        addsd   %xmm0, %xmm0            /* 2 s2 */
        movsd   %xmm9, %xmm2
        subsd   %xmm0, %xmm2            /* s1 - 2 s2 */
        addsd   %xmm11, %xmm2           /* t1 */
        mulsd   %xmm2, %xmm2
        mulsd   .LC1312(%rip), %xmm2

        movsd   %xmm9, %xmm3
        subsd   %xmm11, %xmm3           /* s1 - s3 */
        mulsd   %xmm3, %xmm3
        mulsd   .LC14(%rip), %xmm3
        addsd   %xmm3, %xmm2            /* b2 -> xmm2 */

        /* ---------- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
        movsd   %xmm11, %xmm0
        addsd   %xmm0, %xmm0            /* 2 s3 */
        movsd   %xmm10, %xmm3
        subsd   %xmm0, %xmm3            /* s2 - 2 s3 */
        addsd   %xmm12, %xmm3           /* t2 */
        mulsd   %xmm3, %xmm3
        mulsd   .LC1312(%rip), %xmm3

        movsd   %xmm10, %xmm0
        addsd   %xmm0, %xmm0            /* 2 s2 */
        addsd   %xmm10, %xmm0           /* 3 s2 */
        movsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm4            /* 4 s3 */
        subsd   %xmm4, %xmm0            /* 3 s2 - 4 s3 */
        addsd   %xmm12, %xmm0           /* u2 */
        mulsd   %xmm0, %xmm0
        mulsd   .LC14(%rip), %xmm0
        addsd   %xmm0, %xmm3            /* b3 -> xmm3 */

        /* ---------- tau = |b1 - b3| --------------------------------- */
        movapd  %xmm1, %xmm4
        maxsd   %xmm3, %xmm4            /* max(b1,b3) */
        movapd  %xmm3, %xmm5
        minsd   %xmm1, %xmm5            /* min(b1,b3) */
        subsd   %xmm5, %xmm4            /* tau -> xmm4 */

        /* ---------- ck = 1 + tau/(bk + 1e-36) ----------------------- */
        addsd   .LCeps(%rip), %xmm1
        movapd  %xmm4, %xmm5
        divsd   %xmm1, %xmm5
        addsd   .LC1(%rip), %xmm5       /* c1 -> xmm5 */

        addsd   .LCeps(%rip), %xmm2
        movapd  %xmm4, %xmm6
        divsd   %xmm2, %xmm6
        addsd   .LC1(%rip), %xmm6       /* c2 -> xmm6 */

        addsd   .LCeps(%rip), %xmm3
        movapd  %xmm4, %xmm7
        divsd   %xmm3, %xmm7
        addsd   .LC1(%rip), %xmm7       /* c3 -> xmm7 */

        /* ---------- right face weights 0.1 c1, 0.6 c2, 0.3 c3 -------- */
        movapd  %xmm5, %xmm0
        mulsd   .LC01(%rip), %xmm0      /* a1 */
        movapd  %xmm6, %xmm1
        mulsd   .LC06(%rip), %xmm1      /* a2 */
        movapd  %xmm7, %xmm2
        mulsd   .LC03(%rip), %xmm2      /* a3 */
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3            /* sum */
        divsd   %xmm3, %xmm0            /* w1 */
        divsd   %xmm3, %xmm1            /* w2 */
        divsd   %xmm3, %xmm2            /* w3 */

        /* ---------- right face value -------------------------------- */
        movapd  %xmm8, %xmm4
        addsd   %xmm4, %xmm4            /* 2 s0 */
        movapd  %xmm9, %xmm3
        mulsd   .LC7(%rip), %xmm3       /* 7 s1 */
        subsd   %xmm3, %xmm4            /* 2 s0 - 7 s1 */
        movapd  %xmm10, %xmm3
        mulsd   .LC11(%rip), %xmm3      /* 11 s2 */
        addsd   %xmm3, %xmm4            /* 2 s0 - 7 s1 + 11 s2 */
        divsd   .LC6(%rip), %xmm4       /* p1 */
        mulsd   %xmm0, %xmm4            /* w1 p1 */

        movapd  %xmm10, %xmm3
        mulsd   .LC5(%rip), %xmm3       /* 5 s2 */
        subsd   %xmm9, %xmm3            /* -s1 + 5 s2 */
        movapd  %xmm11, %xmm13
        addsd   %xmm13, %xmm13          /* 2 s3 */
        addsd   %xmm13, %xmm3
        divsd   .LC6(%rip), %xmm3       /* p2 */
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm4

        movapd  %xmm10, %xmm3
        addsd   %xmm3, %xmm3            /* 2 s2 */
        movapd  %xmm11, %xmm13
        mulsd   .LC5(%rip), %xmm13      /* 5 s3 */
        addsd   %xmm13, %xmm3           /* 2 s2 + 5 s3 */
        subsd   %xmm12, %xmm3           /* - s4 */
        divsd   .LC6(%rip), %xmm3       /* p3 */
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm4            /* raw right face -> xmm4 */

        /* ---------- left face weights 0.3 c1, 0.6 c2, 0.1 c3 -------- */
        movapd  %xmm5, %xmm0
        mulsd   .LC03(%rip), %xmm0      /* d1 */
        movapd  %xmm6, %xmm1
        mulsd   .LC06(%rip), %xmm1      /* d2 */
        movapd  %xmm7, %xmm2
        mulsd   .LC01(%rip), %xmm2      /* d3 */
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3            /* sum */
        divsd   %xmm3, %xmm0            /* wl1 */
        divsd   %xmm3, %xmm1            /* wl2 */
        divsd   %xmm3, %xmm2            /* wl3 */

        /* ---------- left face value --------------------------------- */
        movapd  %xmm9, %xmm3
        mulsd   .LC5(%rip), %xmm3       /* 5 s1 */
        subsd   %xmm8, %xmm3            /* -s0 + 5 s1 */
        movapd  %xmm10, %xmm13
        addsd   %xmm13, %xmm13          /* 2 s2 */
        addsd   %xmm13, %xmm3
        divsd   .LC6(%rip), %xmm3       /* l1 */
        mulsd   %xmm0, %xmm3            /* wl1 l1 */

        movapd  %xmm9, %xmm13
        addsd   %xmm13, %xmm13          /* 2 s1 */
        movapd  %xmm10, %xmm14
        mulsd   .LC5(%rip), %xmm14      /* 5 s2 */
        addsd   %xmm14, %xmm13          /* 2 s1 + 5 s2 */
        subsd   %xmm11, %xmm13          /* - s3 */
        divsd   .LC6(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        addsd   %xmm13, %xmm3

        movapd  %xmm10, %xmm13
        mulsd   .LC11(%rip), %xmm13     /* 11 s2 */
        movapd  %xmm11, %xmm14
        mulsd   .LC7(%rip), %xmm14      /* 7 s3 */
        subsd   %xmm14, %xmm13          /* 11 s2 - 7 s3 */
        movapd  %xmm12, %xmm14
        addsd   %xmm14, %xmm14          /* 2 s4 */
        addsd   %xmm14, %xmm13
        divsd   .LC6(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm3           /* raw left face -> xmm3 */

        /* ---------- blend each face with the cell value -------------- */
        movapd  %xmm15, %xmm0
        mulsd   %xmm3, %xmm0            /* flat * left */
        movapd  %xmm15, %xmm1
        mulsd   %xmm4, %xmm1            /* flat * right */
        movsd   .LC1(%rip), %xmm2
        subsd   %xmm15, %xmm2           /* 1 - flat */
        mulsd   %xmm10, %xmm2           /* (1 - flat) * s2 */
        addsd   %xmm2, %xmm0            /* left  face */
        addsd   %xmm2, %xmm1            /* right face */

        /* ---------- monotonicity: (right-s2)*(s2-left) <= 0 ? ------- */
        movapd  %xmm1, %xmm2
        subsd   %xmm10, %xmm2           /* right - s2 */
        movapd  %xmm10, %xmm3
        subsd   %xmm0, %xmm3            /* s2 - left */
        mulsd   %xmm3, %xmm2            /* product */
        comisd  .LC0(%rip), %xmm2
        ja      .Lnolimit
        movapd  %xmm10, %xmm0           /* both faces -> s2 */
        movapd  %xmm10, %xmm1
.Lnolimit:
        movsd   %xmm0, (%r12)           /* qm[7*i+v] */
        movsd   %xmm1, (%r13)           /* qp[7*i+v] */

        /* ---------- next variable ----------------------------------- */
        addq    $8, %rax
        addq    $8, %r12
        addq    $8, %r13
        decl    %ecx
        jnz     .Lvar

        /* ---------- floors: density (v=0) and pressure (v=4) -------- */
        movsd   0(%r10), %xmm0
        movsd   0(%r11), %xmm1
        maxsd   0(%rsp), %xmm0          /* smalldens */
        maxsd   0(%rsp), %xmm1
        movsd   %xmm0, 0(%r10)
        movsd   %xmm1, 0(%r11)

        movsd   32(%r10), %xmm0
        movsd   32(%r11), %xmm1
        maxsd   8(%rsp), %xmm0          /* smallpres */
        maxsd   8(%rsp), %xmm1
        movsd   %xmm0, 32(%r10)
        movsd   %xmm1, 32(%r11)

        /* ---------- next cell --------------------------------------- */
        addq    $56, %r9
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell

.Ldone:
        addq    $24, %rsp
        popq    %r13
        popq    %r12
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .p2align 4
.LC0:   .double 0.0
.LC1:   .double 1.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC14:  .double 0.25
.LC1312:.double 1.083333333333333333333333333333333333333
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6
.LCeps: .double 1e-36
