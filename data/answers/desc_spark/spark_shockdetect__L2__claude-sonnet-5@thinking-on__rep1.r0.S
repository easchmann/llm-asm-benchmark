/* call-id: 501296 */
        .section .rodata
        .align 8
const_half:
        .quad 0x3FE0000000000000      /* 0.5 */
const_negtenth:
        .quad 0xBFB999999999999A      /* -0.1 */
const_absmask:
        .quad 0x7FFFFFFFFFFFFFFF      /* mask to clear sign bit */

        .text
        .globl spark_shockdetect
        .type spark_shockdetect,@function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 */
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        /* preload constants into dedicated xmm regs, kept for whole loop */
        movsd   const_half(%rip), %xmm13
        movsd   const_negtenth(%rip), %xmm14
        movsd   const_absmask(%rip), %xmm15

        xorq    %r8, %r8        /* i = 0 */
        movq    %rsi, %r9       /* r9 points at "left" cell (index i-1) base */
        movq    %rdx, %r10      /* r10 points at shock[i] */

.Lloop:
        cmpq    %rdi, %r8
        jge     .Ldone

        /* ---- left cell (offset 0 from r9) ---- */
        movsd   32(%r9), %xmm1      /* p_left */
        movsd   (%r9), %xmm7        /* rho_left */
        movsd   40(%r9), %xmm8      /* gamma_left */
        maxsd   %xmm0, %xmm7        /* max(rho,tiny) */
        mulsd   %xmm1, %xmm8        /* gamma*p */
        divsd   %xmm7, %xmm8
        sqrtsd  %xmm8, %xmm2        /* c_left */

        /* ---- mid cell (offset 56 from r9) ---- */
        movsd   88(%r9), %xmm3      /* p_mid */
        movsd   56(%r9), %xmm7
        movsd   96(%r9), %xmm8
        maxsd   %xmm0, %xmm7
        mulsd   %xmm3, %xmm8
        divsd   %xmm7, %xmm8
        sqrtsd  %xmm8, %xmm4        /* c_mid */

        /* ---- right cell (offset 112 from r9) ---- */
        movsd   144(%r9), %xmm5     /* p_right */
        movsd   112(%r9), %xmm7
        movsd   152(%r9), %xmm8
        maxsd   %xmm0, %xmm7
        mulsd   %xmm5, %xmm8
        divsd   %xmm7, %xmm8
        sqrtsd  %xmm8, %xmm6        /* c_right */

        /* velocities */
        movsd   8(%r9), %xmm9       /* u_left */
        movsd   120(%r9), %xmm10    /* u_right */

        /* G = |0.5*(p_right - p_left)|  (computed before p_left/p_right are clobbered) */
        movsd   %xmm5, %xmm11
        subsd   %xmm1, %xmm11
        mulsd   %xmm13, %xmm11
        andpd   %xmm15, %xmm11

        /* D = 0.5*(u_right - u_left) */
        subsd   %xmm9, %xmm10
        mulsd   %xmm13, %xmm10

        /* p_min = min(p_left,p_mid,p_right); then *0.5 */
        minsd   %xmm3, %xmm1
        minsd   %xmm5, %xmm1
        mulsd   %xmm13, %xmm1        /* p_min_half */

        /* c_min = min(c_left,c_mid,c_right); then * -0.1 */
        minsd   %xmm4, %xmm2
        minsd   %xmm6, %xmm2
        mulsd   %xmm14, %xmm2        /* -0.1 * c_min */

        /* cond1: G >= p_min_half */
        comisd  %xmm1, %xmm11
        setae   %al

        /* cond2: D <= (-0.1*c_min) */
        comisd  %xmm2, %xmm10
        setbe   %cl

        andb    %cl, %al
        movzbq  %al, %rax
        movq    %rax, (%r10)

        addq    $56, %r9
        addq    $8, %r10
        incq    %r8
        jmp     .Lloop

.Ldone:
        ret

        .size spark_shockdetect, .-spark_shockdetect
