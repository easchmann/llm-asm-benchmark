.text
.globl  prefix_sum
.type   prefix_sum, @function
.align  16
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (count, >=1)
     * rsi = a (input array)
     * rdx = out (output array)
     * a and out do not overlap.
     * Callee-saved: rbx, rbp, r12-r15.
     */

    testq   %rdi, %rdi
    jle     .Lexit

    /* ------------------------------------------------------------
     * Scalar prologue: process elements until 'out' is 32-byte aligned
     * ------------------------------------------------------------ */
    movq    %rdx, %rcx
    andq    $31, %rcx           /* misalignment in bytes (0, 8, 16, 24) */
    jz      .Lvec_init          /* already aligned */

    shrq    $3, %rcx            /* misaligned elements (0..3) */
    movq    $4, %r8
    subq    %rcx, %r8           /* r8 = elements needed to align (1..3) */
    cmpq    %rdi, %r8
    jg      .Lscalar_only       /* n < elements to align: process all scalar */

    /* We have n >= r8 (1..3). Process r8 elements scalar. */
    xorq    %rax, %rax          /* running sum */
    movq    %rsi, %r10
    movq    %rdx, %r11
    movq    %r8, %r12           /* loop counter (callee-saved) */
.Lprologue_loop:
    addq    (%r10), %rax
    movq    %rax, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r12
    jnz     .Lprologue_loop

    movq    %r10, %rsi
    movq    %r11, %rdx
    subq    %r8, %rdi
    testq   %rdi, %rdi
    jz      .Lexit

.Lvec_init:
    /* Vectorized main loop (AVX2, 4 elements per iteration) */
    /* rdi = n (>=4), rsi = a, rdx = out, rax = running sum */
    vxorpd  %ymm1, %ymm1, %ymm1     /* ymm1 = zero */
    testq   %rax, %rax
    jz      .Lvec_loop
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = broadcast running sum */

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    /* Load 4 elements */
    vmovupd (%rsi), %ymm2           /* ymm2 = [a0, a1, a2, a3] */

    /* Inclusive prefix sum (SWAR) using AVX2 instructions */
    /* Step 1: offset 1 -> [0, a0, a1, a2] */
    vpermq  $0x93, %ymm2, %ymm3     /* ymm3 = [a3, a0, a1, a2] */
    vpslldq $8, %ymm3, %ymm3        /* ymm3 = [0, a3, a0, a1] */
    vpunpckhqdq %ymm1, %ymm2, %ymm4 /* ymm4 = [a1, 0, a3, 0] */
    vpunpcklqdq %ymm2, %ymm1, %ymm5 /* ymm5 = [a0, 0, a2, 0] */
    vpor    %ymm4, %ymm5, %ymm4     /* ymm4 = [a1, 0, a3, 0] | [a0, 0, a2, 0] = [a0, a1, a2, a3]? No. */
    /* Correct shift right 1 element (64-bit) using standard AVX2: */
    vpsrldq $8, %ymm2, %ymm3        /* ymm3 = [0, a0, a1, a2] */
    vpaddq  %ymm3, %ymm2, %ymm2     /* ymm2 = [a0, a0+a1, a1+a2, a2+a3] */

    /* Step 2: offset 2 -> [0, 0, a0, a0+a1] */
    vpsrldq $16, %ymm2, %ymm3       /* ymm3 = [0, 0, a0, a0+a1] */
    vpaddq  %ymm3, %ymm2, %ymm2     /* ymm2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* Add running sum */
    vpaddq  %ymm0, %ymm2, %ymm2

    /* Store */
    vmovupd %ymm2, (%rdx)

    /* Update running sum = last element (lane 3) */
    vextracti128 $1, %ymm2, %xmm3   /* xmm3 = high 128 = [lane2, lane3] */
    vpextrq $1, %xmm3, %rax         /* rax = lane3 */
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0       /* update ymm0 broadcast */

    /* Advance */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lvec_loop

.Lscalar_only:
    /* n is small (1..3) and out misaligned, or n < 4 at start */
    xorq    %rax, %rax
.Lscalar_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop
    jmp     .Lexit

.Lscalar_tail:
    /* 0..3 elements remaining after vector loop */
    testq   %rdi, %rdi
    jz      .Lexit
    jmp     .Lscalar_loop

.Lexit:
    vzeroupper
    ret

.size   prefix_sum, .-prefix_sum
