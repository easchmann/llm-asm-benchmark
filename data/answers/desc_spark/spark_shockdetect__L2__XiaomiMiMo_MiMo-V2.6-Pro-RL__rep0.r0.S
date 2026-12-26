/*
 * spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * Arrangement of q: cell j (j = -1 .. n) occupies the 7 consecutive doubles
 * starting at byte offset 56*(j+1) in the order
 *      0: rho   1: u_x   2: u_y   3: u_z   4: p   5: gamma   6: e
 * For the iteration on cell i we let r8 = q + 56*i point at cell (i-1):
 *      +0  rho_{i-1}   +32 p_{i-1}   +40 gamma_{i-1}   +8  u_{i-1}
 *      +56 rho_i       +88 p_i       +96 gamma_i
 *      +112 rho_{i+1}  +144 p_{i+1}  +152 gamma_{i+1}   +120 u_{i+1}
 *
 *      c_j = sqrt( gamma_j * p_j / max(rho_j, tiny) )
 *      p_min = min(p_{i-1}, p_i, p_{i+1})
 *      c_min = min(c_{i-1}, c_i, c_{i+1})
 *      G_i   = 0.5 * |p_{i+1} - p_{i-1}|
 *      D_i   = 0.5 * (u_{i+1} - u_{i-1})
 *      shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min) ? 1 : 0
 *
 * System V: n = %rdi, q = %rsi, tiny = %xmm0, shock = %rdx
 */

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %r8               /* r8 -> cell (i-1) block: q + 56*i */
        movq    %rdi, %r9               /* cells remaining */

        .p2align 4
.Lloop:
        /* ---------------- loads ---------------- */
        movsd    0(%r8), %xmm1          /* rho_{i-1}   */
        movsd   32(%r8), %xmm2          /* p_{i-1}     */
        movsd   40(%r8), %xmm3          /* gamma_{i-1} */
        movsd   56(%r8), %xmm4          /* rho_i       */
        movsd   88(%r8), %xmm5          /* p_i         */
        movsd   96(%r8), %xmm6          /* gamma_i     */
        movsd  112(%r8), %xmm7          /* rho_{i+1}   */
        movsd  144(%r8), %xmm8          /* p_{i+1}     */
        movsd  152(%r8), %xmm9          /* gamma_{i+1} */
        movsd    8(%r8), %xmm10         /* u_{i-1}     */
        movsd  120(%r8), %xmm11         /* u_{i+1}     */

        /* -------------- sound speeds ------------ */
        maxsd   %xmm0, %xmm1            /* max(rho_{i-1}, tiny)     */
        mulsd   %xmm2, %xmm3            /* gamma_{i-1} * p_{i-1}    */
        divsd   %xmm1, %xmm3
        sqrtsd  %xmm3, %xmm3            /* c_{i-1}                  */

        maxsd   %xmm0, %xmm4
        mulsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6
        sqrtsd  %xmm6, %xmm6            /* c_i                      */

        maxsd   %xmm0, %xmm7
        mulsd   %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        sqrtsd  %xmm9, %xmm9            /* c_{i+1}                  */

        /* ---- G = 0.5 * |p_{i+1} - p_{i-1}| ---- */
        movsd   %xmm8, %xmm12
        subsd   %xmm2, %xmm12           /* +diff                    */
        movsd   %xmm2, %xmm13
        subsd   %xmm8, %xmm13           /* -diff                    */
        maxsd   %xmm13, %xmm12          /* |diff|                   */
        mulsd   .LC_half(%rip), %xmm12  /* G                        */

        /* -------- D = 0.5*(u_{i+1} - u_{i-1}) -------- */
        movsd   %xmm11, %xmm14
        subsd   %xmm10, %xmm14
        mulsd   .LC_half(%rip), %xmm14  /* D                        */

        /* ----------- p_min , c_min , thresholds ---------- */
        minsd   %xmm5, %xmm2
        minsd   %xmm8, %xmm2            /* p_min                    */
        minsd   %xmm6, %xmm3
        minsd   %xmm9, %xmm3            /* c_min                    */
        mulsd   .LC_half(%rip), %xmm2   /* 0.5 * p_min              */
        mulsd   .LC_negten(%rip), %xmm3 /* -0.1 * c_min             */

        /* ------------------- tests ------------------- */
        xorl    %eax, %eax
        comisd  %xmm2, %xmm12           /* flags describe G ? 0.5*p_min */
        setae   %al                     /* G >= 0.5*p_min           */
        xorl    %ecx, %ecx
        comisd  %xmm14, %xmm3           /* flags describe (-0.1*c_min) ? D */
        setae   %cl                     /* D <= -0.1*c_min          */
        andb    %cl, %al
        movq    %rax, (%rdx)

        addq    $8, %rdx
        addq    $56, %r8
        decq    %r9
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5
.LC_negten:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
