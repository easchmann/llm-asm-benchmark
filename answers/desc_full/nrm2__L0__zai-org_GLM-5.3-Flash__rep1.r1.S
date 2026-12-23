        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* rdi = n, rsi = x, result in xmm0 (low double) */

        /* s = 0.0 (zero extends to full xmm0) */
        pxor    %xmm0, %xmm0

        movq    %rdi, %rax              /* loop counter: number of elements left */
        testq   %rax, %rax
        je      .Ldone

        /* ---- strictly sequential accumulation, exactly matching
           double s = 0.0; for i: s += x[i]*x[i]; ----
           Each product is rounded to double (mulsd) and added to the
           running sum in ascending order (addsd), so the rounding
           sequence is identical to the scalar C loop.               */
.Lloop:
        movsd   (%rsi), %xmm1           /* x[i] */
        mulsd   %xmm1, %xmm1            /* x[i] * x[i]  (rounded to double) */
        addsd   %xmm1, %xmm0            /* s += x[i]*x[i] (in order) */
        addq    $8, %rsi
        subq    $1, %rax
        jne     .Lloop

.Ldone:
        sqrtsd  %xmm0, %xmm0            /* return sqrt(s) */
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
