/* spark_rkupdate: x86-64 SysV, GNU as (AT&T), SSE2 only.
 *
 * Arguments:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Leaf function: no calls, no callee-saved registers touched.
 * Per-cell W[0..4] are staged in the red zone at -48(%rsp)..-16(%rsp).
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* xmm7 = -(dt/dx) */
        movapd  %xmm0, %xmm7
        divsd   %xmm1, %xmm7            /* xmm7 = dt/dx */
        movabsq $0x8000000000000000, %rax
        movq    %rax, %xmm8
        xorpd   %xmm8, %xmm7            /* xmm7 = -(dt/dx) */

        /* xmm8 = 0.5 */
        movabsq $0x3FE0000000000000, %rax
        movq    %rax, %xmm8

        movq    %rsi, %r8               /* s0 cell pointer */
        movq    %rdx, %r9               /* s  cell pointer */
        movq    %rcx, %r10              /* flux face-i pointer */

.Lcell:
        movsd   (%r8), %xmm9            /* rho0 */
        movsd   (%r9), %xmm10           /* rho  */

        /* ---- k = 0 : mass ---- */
        movapd  %xmm9, %xmm14           /* U0[0] = rho0 */
        mulsd   %xmm2, %xmm14           /* c1*U0[0] */
        movapd  %xmm10, %xmm15          /* Us[0] = rho */
        mulsd   %xmm3, %xmm15           /* c2*Us[0] */
        addsd   %xmm15, %xmm14
        movsd   (%r10), %xmm11          /* flux[i][0] */
        movsd   40(%r10), %xmm12        /* flux[i+1][0] */
        subsd   %xmm11, %xmm12          /* diff */
        mulsd   %xmm7, %xmm12           /* -(dt/dx)*diff */
        mulsd   %xmm4, %xmm12           /* c3*(...) */
        addsd   %xmm12, %xmm14
        movsd   %xmm14, -48(%rsp)       /* W[0] */

        /* ---- k = 1 : x-momentum ---- */
        movsd   8(%r8), %xmm14          /* vx0 */
        mulsd   %xmm9, %xmm14           /* U0[1] = rho0*vx0 */
        mulsd   %xmm2, %xmm14
        movsd   8(%r9), %xmm15          /* vx */
        mulsd   %xmm10, %xmm15          /* Us[1] = rho*vx */
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm14
        movsd   8(%r10), %xmm11
        movsd   48(%r10), %xmm12
        subsd   %xmm11, %xmm12
        mulsd   %xmm7, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm14
        movsd   %xmm14, -40(%rsp)       /* W[1] */

        /* ---- k = 2 : y-momentum ---- */
        movsd   16(%r8), %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   %xmm2, %xmm14
        movsd   16(%r9), %xmm15
        mulsd   %xmm10, %xmm15
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm14
        movsd   16(%r10), %xmm11
        movsd   56(%r10), %xmm12
        subsd   %xmm11, %xmm12
        mulsd   %xmm7, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm14
        movsd   %xmm14, -32(%rsp)       /* W[2] */

        /* ---- k = 3 : z-momentum ---- */
        movsd   24(%r8), %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   %xmm2, %xmm14
        movsd   24(%r9), %xmm15
        mulsd   %xmm10, %xmm15
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm14
        movsd   24(%r10), %xmm11
        movsd   64(%r10), %xmm12
        subsd   %xmm11, %xmm12
        mulsd   %xmm7, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm14
        movsd   %xmm14, -24(%rsp)       /* W[3] */

        /* ---- k = 4 : energy ---- */
        movsd   32(%r8), %xmm14         /* E0 */
        mulsd   %xmm9, %xmm14           /* U0[4] = rho0*E0 */
        mulsd   %xmm2, %xmm14
        movsd   32(%r9), %xmm15         /* E */
        mulsd   %xmm10, %xmm15          /* Us[4] = rho*E */
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm14
        movsd   32(%r10), %xmm11
        movsd   72(%r10), %xmm12
        subsd   %xmm11, %xmm12
        mulsd   %xmm7, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm14
        movsd   %xmm14, -16(%rsp)       /* W[4] */

        /* ---- primitive recovery ---- */
        movsd   -48(%rsp), %xmm9
        maxsd   %xmm5, %xmm9            /* rho' = max(W0, smalldens) */

        movsd   -40(%rsp), %xmm10
        divsd   %xmm9, %xmm10           /* vx' = W1/rho' */
        movsd   -32(%rsp), %xmm11
        divsd   %xmm9, %xmm11           /* vy' */
        movsd   -24(%rsp), %xmm12
        divsd   %xmm9, %xmm12           /* vz' */

        movsd   -16(%rsp), %xmm13
        divsd   %xmm9, %xmm13           /* W4/rho' */
        maxsd   %xmm6, %xmm13           /* E' = max(W4/rho', smalle) */

        /* xmm14 = 0.5*(vx'^2 + vy'^2 + vz'^2) */
        movapd  %xmm10, %xmm14
        mulsd   %xmm14, %xmm14          /* vx'^2 */
        movapd  %xmm11, %xmm15
        mulsd   %xmm15, %xmm15          /* vy'^2 */
        addsd   %xmm15, %xmm14
        movapd  %xmm12, %xmm15
        mulsd   %xmm15, %xmm15          /* vz'^2 */
        addsd   %xmm15, %xmm14
        mulsd   %xmm8, %xmm14           /* 0.5*sum */

        /* e' = max(E' - 0.5*sum, smalle) */
        movapd  %xmm13, %xmm15
        subsd   %xmm14, %xmm15
        maxsd   %xmm6, %xmm15

        /* ---- store s[i] ---- */
        movsd   %xmm9,  (%r9)
        movsd   %xmm10, 8(%r9)
        movsd   %xmm11, 16(%r9)
        movsd   %xmm12, 24(%r9)
        movsd   %xmm13, 32(%r9)
        movsd   %xmm15, 40(%r9)

        /* advance to next cell / face */
        addq    $48, %r8                /* 6 doubles */
        addq    $48, %r9                /* 6 doubles */
        addq    $40, %r10               /* 5 doubles (one face) */
        decq    %rdi
        jnz     .Lcell

.Ldone:
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
