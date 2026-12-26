/* call-id: 460741 */
        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect,@function

spark_shockdetect:
        /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

        movapd  %xmm0, %xmm15          /* xmm15 = tiny, kept for whole call */

        /* build abs-value mask (0x7FFFFFFFFFFFFFFF per 64-bit lane) in xmm14 */
        pcmpeqd %xmm14, %xmm14
        psrlq   $1, %xmm14

        testq   %rdi, %rdi
        jle     .Lret

.Lloop:
        /* load cell i-1 (at rsi), cell i (at rsi+56), cell i+1 (at rsi+112) */
        movsd   (%rsi), %xmm1          /* density_m1 */
        movsd   8(%rsi), %xmm2         /* u_m1 */
        movsd   32(%rsi), %xmm3        /* p_m1 */
        movsd   40(%rsi), %xmm4        /* gamma_m1 */

        movsd   56(%rsi), %xmm6        /* density_0 */
        movsd   88(%rsi), %xmm5        /* p_0 */
        movsd   96(%rsi), %xmm7        /* gamma_0 */

        movsd   112(%rsi), %xmm8       /* density_p1 */
        movsd   120(%rsi), %xmm9       /* u_p1 */
        movsd   144(%rsi), %xmm10      /* p_p1 */
        movsd   152(%rsi), %xmm11      /* gamma_p1 */

        /* effective densities: max(density, tiny) */
        maxsd   %xmm15, %xmm1          /* density_m1_eff */
        maxsd   %xmm15, %xmm6          /* density_0_eff  */
        maxsd   %xmm15, %xmm8          /* density_p1_eff */

        /* squared sound speeds: gamma*p/density_eff */
        mulsd   %xmm3, %xmm4           /* xmm4 = gamma_m1*p_m1 */
        divsd   %xmm1, %xmm4           /* xmm4 = cs2_m1 */

        mulsd   %xmm5, %xmm7           /* xmm7 = gamma_0*p_0 */
        divsd   %xmm6, %xmm7           /* xmm7 = cs2_0 */

        mulsd   %xmm10, %xmm11         /* xmm11 = gamma_p1*p_p1 */
        divsd   %xmm8, %xmm11          /* xmm11 = cs2_p1 */

        /* min cs^2, then sqrt once (monotonic) -> min sound speed */
        movapd  %xmm4, %xmm12
        minsd   %xmm7, %xmm12
        minsd   %xmm11, %xmm12
        sqrtsd  %xmm12, %xmm12          /* xmm12 = min_cs */

        /* min pressure among the three cells */
        movapd  %xmm3, %xmm13
        minsd   %xmm5, %xmm13
        minsd   %xmm10, %xmm13          /* xmm13 = min_p */

        /* |p_p1 - p_m1| */
        movapd  %xmm10, %xmm0
        subsd   %xmm3, %xmm0
        andpd   %xmm14, %xmm0           /* xmm0 = abs_diff_p */

        /* cond1: abs_diff_p >= min_p */
        xor     %eax, %eax
        ucomisd %xmm13, %xmm0
        setae   %al

        /* diff_u = u_p1 - u_m1 */
        movapd  %xmm9, %xmm0
        subsd   %xmm2, %xmm0

        /* threshold = -0.2 * min_cs */
        movsd   neg_pt2(%rip), %xmm1
        mulsd   %xmm12, %xmm1

        /* cond2: diff_u <= threshold */
        xor     %r10d, %r10d
        ucomisd %xmm1, %xmm0
        setbe   %r10b

        andl    %r10d, %eax             /* eax = cond1 && cond2 (0/1) */

        movq    %rax, (%rdx)

        addq    $56, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

.Lret:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align 8
neg_pt2:
        .double -0.2
