/*
 * spark_shockdetect
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:  %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock
 *
 * q[] holds the n+2 cells i = -1 .. n, 7 doubles per cell, laid out as
 *   [0] rho, [1] u, [2] v, [3] w, [4] p, [5] gamma, [6] e
 * so value v of cell i is q[7*(i+1)+v] and byte-base(i) = q + 56*i
 * (cell -1 starts at q+0, cell 0 at q+56, cell 1 at q+112, ...).
 *
 * sound speed:  c_j = sqrt(gamma_j * p_j / max(rho_j, tiny))
 *
 * for each output cell i (0 <= i < n), with %rsi pointing at cell i-1:
 *   p_min = min(p_{i-1}, p_i, p_{i+1})
 *   c_min = min(c_{i-1}, c_i, c_{i+1})
 *   D     = 0.5*(u_{i+1} - u_{i-1})
 *   G     = 0.5*|p_{i+1} - p_{i-1}|
 *   shock[i] = (G >= 0.5*p_min && D <= -0.1*c_min) ? 1 : 0;
 *
 * The c_j values are produced with one sqrtsd per cell by keeping a
 * rolling triple (c_{i-1}, c_i, c_{i+1}) in %xmm10/%xmm11/%xmm12.
 * Only caller-saved registers are used, so the routine is a leaf with
 * no stack frame.
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        /* n >= 1 is guaranteed, but be robust */
        testq   %rdi, %rdi
        jle     .Ldone

        /* constants and masks */
        movabsq $0x3FE0000000000000, %rax        /* 0.5            */
        movq    %rax, %xmm14
        movabsq $0x3FB999999999999A, %rax        /* 0.1            */
        movq    %rax, %xmm15
        pcmpeqd %xmm8, %xmm8
        psrlq   $1, %xmm8                        /* 0x7fff..ff     */
        pcmpeqd %xmm9, %xmm9
        psllq   $63, %xmm9                       /* 0x8000..00     */
        movapd  %xmm0, %xmm13                    /* tiny           */

        /* ---- c_{-1}  (cell -1 lives at 0(%rsi)) -------------------- */
        movsd   0(%rsi), %xmm1                   /* rho_{-1}       */
        maxsd   %xmm13, %xmm1                   /* max(rho,tiny)  */
        movsd   32(%rsi), %xmm2                 /* p_{-1}         */
        movsd   40(%rsi), %xmm3                 /* gamma_{-1}     */
        mulsd   %xmm2, %xmm3                    /* gamma*p        */
        divsd   %xmm1, %xmm3                    /* / max(rho,tiny)*/
        sqrtsd  %xmm3, %xmm10                   /* c_{-1}         */

        /* ---- c_0    (cell 0 lives at 56(%rsi)) --------------------- */
        movsd   56(%rsi), %xmm1                 /* rho_0          */
        maxsd   %xmm13, %xmm1
        movsd   88(%rsi), %xmm2                 /* p_0            */
        movsd   96(%rsi), %xmm3                 /* gamma_0        */
        mulsd   %xmm2, %xmm3
        divsd   %xmm1, %xmm3
        sqrtsd  %xmm3, %xmm11                   /* c_0            */

        .p2align 4
.Lloop:
        /* %rsi = base of cell i-1, %rdx = &shock[i]                  */

        /* pressures of the three participating cells                 */
        movsd   32(%rsi), %xmm1                 /* p_{i-1}        */
        movsd   88(%rsi), %xmm2                 /* p_i            */
        movsd   144(%rsi), %xmm3                /* p_{i+1}        */

        /* c_{i+1} = sqrt(gamma_{i+1}*p_{i+1}/max(rho_{i+1},tiny))    */
        movsd   112(%rsi), %xmm6                /* rho_{i+1}      */
        maxsd   %xmm13, %xmm6                   /* max(rho,tiny)  */
        movsd   152(%rsi), %xmm7                /* gamma_{i+1}    */
        mulsd   %xmm3, %xmm7                    /* gamma*p        */
        divsd   %xmm6, %xmm7
        sqrtsd  %xmm7, %xmm12                   /* c_{i+1}        */

        /* G = 0.5*|p_{i+1} - p_{i-1}|                               */
        movapd  %xmm3, %xmm0
        subsd   %xmm1, %xmm0                    /* p_{i+1}-p_{i-1 }*/
        mulsd   %xmm14, %xmm0                   /* *0.5 (exact)   */
        andpd   %xmm8, %xmm0                    /* abs            */

        /* p_min and 0.5*p_min                                       */
        movapd  %xmm1, %xmm6
        minsd   %xmm2, %xmm6
        minsd   %xmm3, %xmm6                    /* p_min          */
        mulsd   %xmm14, %xmm6                   /* 0.5*p_min      */

        comisd  %xmm6, %xmm0                    /* G >= 0.5*p_min */
        setae   %al

        /* D = 0.5*(u_{i+1} - u_{i-1})                               */
        movsd   8(%rsi), %xmm4                  /* u_{i-1}        */
        movsd   120(%rsi), %xmm5                /* u_{i+1}        */
        subsd   %xmm4, %xmm5
        mulsd   %xmm14, %xmm5                   /* D              */

        /* c_min and -0.1*c_min                                      */
        movapd  %xmm10, %xmm7
        minsd   %xmm11, %xmm7
        minsd   %xmm12, %xmm7                   /* c_min          */
        mulsd   %xmm15, %xmm7                   /* 0.1*c_min      */
        xorpd   %xmm9, %xmm7                    /* -0.1*c_min     */

        comisd  %xmm7, %xmm5                    /* D <= -0.1*c_min*/
        setbe   %cl

        /* combine and store the 0/1 flag as a long                   */
        and     %cl, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx)

        /* roll the sound-speed window: (c_{i-1},c_i,c_{i+1})        */
        movapd  %xmm11, %xmm10
        movapd  %xmm12, %xmm11

        addq    $56, %rsi                       /* next cell i-1  */
        addq    $8, %rdx                        /* next shock[i]  */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
