/* spark_shockdetect implementation for x86-64 Linux, System V ABI */
/* void spark_shockdetect(long n, const double *q, double tiny, long *shock) */

.section .text
.global spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    /* Prologue: save frame pointer and align stack */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $160, %rsp            /* 10 registers * 16 bytes, keeps 16-byte alignment */

    /* Save callee-saved XMM registers (XMM6-XMM15) */
    movapd  %xmm6, 0(%rsp)
    movapd  %xmm7, 16(%rsp)
    movapd  %xmm8, 32(%rsp)
    movapd  %xmm9, 48(%rsp)
    movapd  %xmm10, 64(%rsp)
    movapd  %xmm11, 80(%rsp)
    movapd  %xmm12, 96(%rsp)
    movapd  %xmm13, 112(%rsp)
    movapd  %xmm14, 128(%rsp)
    movapd  %xmm15, 144(%rsp)

    /* Arguments:
       rdi = n
       rsi = q
       xmm0 = tiny
       rdx = shock
    */

    /* Save tiny in xmm12 */
    movapd  %xmm0, %xmm12

    /* Load constants: 0.5, 0.1, abs_mask (0x7fffffffffffffff) */
    movsd   .Lconst_half(%rip), %xmm13
    movsd   .Lconst_tenth(%rip), %xmm14
    movq    .Lconst_abs_mask(%rip), %xmm15

    /* Check n <= 0 */
    testq   %rdi, %rdi
    jle     .Lend

    /* Loop index i in rcx, base offset (56*i) in r8 */
    xorq    %rcx, %rcx
    xorq    %r8, %r8

.Lloop:
    /* Load cell i-1 (base = r8) */
    movsd   0(%rsi, %r8), %xmm0     /* rho_im1 */
    movsd   8(%rsi, %r8), %xmm1     /* u_im1 */
    movsd   32(%rsi, %r8), %xmm2    /* p_im1 */
    movsd   40(%rsi, %r8), %xmm3    /* gamma_im1 */

    /* Load cell i (base = r8 + 56) */
    movsd   56(%rsi, %r8), %xmm4    /* rho_i */
    movsd   64(%rsi, %r8), %xmm5    /* u_i (unused) */
    movsd   88(%rsi, %r8), %xmm6    /* p_i */
    movsd   96(%rsi, %r8), %xmm7    /* gamma_i */

    /* Load cell i+1 (base = r8 + 112) */
    movsd   112(%rsi, %r8), %xmm8   /* rho_ip1 */
    movsd   120(%rsi, %r8), %xmm9   /* u_ip1 */
    movsd   144(%rsi, %r8), %xmm10  /* p_ip1 */
    movsd   152(%rsi, %r8), %xmm11  /* gamma_ip1 */

    /* gamma * p (store in gamma registers) */
    mulsd   %xmm2, %xmm3            /* xmm3 = gamma_im1 * p_im1 */
    mulsd   %xmm6, %xmm7            /* xmm7 = gamma_i * p_i */
    mulsd   %xmm10, %xmm11          /* xmm11 = gamma_ip1 * p_ip1 */

    /* max(rho, tiny) */
    maxsd   %xmm12, %xmm0           /* xmm0 = max(rho_im1, tiny) */
    maxsd   %xmm12, %xmm4           /* xmm4 = max(rho_i, tiny) */
    maxsd   %xmm12, %xmm8           /* xmm8 = max(rho_ip1, tiny) */

    /* (gamma*p) / max(rho, tiny) */
    divsd   %xmm0, %xmm3
    divsd   %xmm4, %xmm7
    divsd   %xmm8, %xmm11

    /* sqrt -> sound speeds */
    sqrtsd  %xmm3, %xmm3            /* c_im1 */
    sqrtsd  %xmm7, %xmm7            /* c_i */
    sqrtsd  %xmm11, %xmm11          /* c_ip1 */

    /* Save p_im1 and p_ip1 before computing p_min */
    movapd  %xmm2, %xmm0            /* xmm0 = p_im1 */
    movapd  %xmm10, %xmm4           /* xmm4 = p_ip1 */

    /* p_min = min(p_im1, p_i, p_ip1) */
    minsd   %xmm6, %xmm2
    minsd   %xmm10, %xmm2           /* xmm2 = p_min */

    /* c_min = min(c_im1, c_i, c_ip1) */
    minsd   %xmm7, %xmm3
    minsd   %xmm11, %xmm3           /* xmm3 = c_min */

    /* D = 0.5 * (u_ip1 - u_im1) */
    subsd   %xmm1, %xmm9            /* xmm9 = u_ip1 - u_im1 */
    mulsd   %xmm13, %xmm9           /* xmm9 = D */

    /* G = |0.5 * (p_ip1 - p_im1)| */
    subsd   %xmm0, %xmm4            /* xmm4 = p_ip1 - p_im1 */
    mulsd   %xmm13, %xmm4           /* xmm4 = 0.5*(p_ip1 - p_im1) */
    andpd   %xmm15, %xmm4           /* xmm4 = G (absolute value) */

    /* Condition 1: G >= 0.5 * p_min */
    mulsd   %xmm13, %xmm2           /* xmm2 = 0.5 * p_min */
    cmpnltpd %xmm2, %xmm4           /* xmm4 = (G >= 0.5*p_min) ? all_ones : 0 */

    /* Condition 2: D <= -0.1 * c_min  <=>  D + 0.1*c_min <= 0 */
    mulsd   %xmm14, %xmm3           /* xmm3 = 0.1 * c_min */
    addsd   %xmm9, %xmm3            /* xmm3 = D + 0.1*c_min */
    xorpd   %xmm5, %xmm5            /* xmm5 = 0.0 */
    cmplepd %xmm5, %xmm3            /* xmm3 = (D + 0.1*c_min <= 0) ? all_ones : 0 */

    /* Combine conditions */
    andpd   %xmm3, %xmm4            /* xmm4 = condition1 & condition2 */

    /* Convert to integer 0/1 and store */
    movmskpd %xmm4, %eax            /* eax = mask bits */
    andl    $1, %eax                /* keep only bit 0 */
    movq    %rax, (%rdx, %rcx, 8)   /* shock[i] = eax */

    /* Next iteration */
    addq    $1, %rcx
    addq    $56, %r8
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lend:
    /* Restore callee-saved XMM registers */
    movapd  0(%rsp), %xmm6
    movapd  16(%rsp), %xmm7
    movapd  32(%rsp), %xmm8
    movapd  48(%rsp), %xmm9
    movapd  64(%rsp), %xmm10
    movapd  80(%rsp), %xmm11
    movapd  96(%rsp), %xmm12
    movapd  112(%rsp), %xmm13
    movapd  128(%rsp), %xmm14
    movapd  144(%rsp), %xmm15

    addq    $160, %rsp
    popq    %rbp
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Lconst_half:
    .double 0.5
.Lconst_tenth:
    .double 0.1
.Lconst_abs_mask:
    .quad 0x7fffffffffffffff
