/*
 * lower_bound implementation using AVX2 vectorized binary search.
 * Finds the first index i in sorted[0..n-1] where sorted[i] >= key
 * for each key in keys array.
 */
.section .text
.global lower_bound
.type lower_bound, @function

.align 32
lower_bound:
    /* Register assignment per System V AMD64 ABI:
     * RDI = n (long)
     * RSI = sorted (const long*)
     * RDX = q (long)
     * RCX = keys (const long*)
     * R8  = idx (long*)
     */

    /* Save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move parameters to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* sorted */
    movq    %rdx, %r14        /* q */
    movq    %rcx, %r15        /* keys */
    /* r8 = idx already in place */

    /* Check if q <= 4 for scalar fallback */
    cmpq    $4, %r14
    jle     .L_scalar_loop

    /* Vectorized loop: process 4 keys at a time */
    movq    %r14, %rbp        /* q counter */
    shrq    $2, %rbp          /* q / 4 */
    testq   %rbp, %rbp
    je      .L_scalar_remainder

.L_vec_loop:
    /* Load 4 keys from keys array */
    vmovdqu (%r15), %ymm0     /* load 4 keys (unaligned) */

    /* Initialize low = 0, high = n for all 4 lanes */
    vpxor   %ymm1, %ymm1, %ymm1   /* low = 0 */
    vpbroadcastq %r12, %ymm2      /* high = n */

    /* Binary search loop */
.L_binsearch_vec:
    /* mid = (low + high) >> 1 */
    vpaddq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm4      /* mid */

    /* Check if low < high for any lane */
    vpcmpgtq %ymm1, %ymm2, %ymm5  /* low > high? */
    vptest  %ymm5, %ymm5
    jne     .L_binsearch_done_vec /* all lanes done (low >= high) */

    /* Scatter/gather: load sorted[mid] for each lane */
    /* Extract each 64-bit lane from ymm4 (mid) and load from sorted */
    vmovq   %xmm4, %rax           /* lane 0 */
    movq    (%r13,%rax,8), %rbx
    vmovq   %rbx, %xmm6

    vpextrq $1, %xmm4, %rax       /* lane 1 */
    movq    (%r13,%rax,8), %rbx
    vpinsrq $1, %rbx, %xmm6, %xmm6
    vinserti128 $1, %xmm6, %ymm6, %ymm6

    vpextrq $2, %xmm4, %rax       /* lane 2 */
    movq    (%r13,%rax,8), %rbx
    vpinsrq $2, %rbx, %xmm6, %xmm6
    vinserti128 $1, %xmm6, %ymm6, %ymm6

    vpextrq $3, %xmm4, %rax       /* lane 3 */
    movq    (%r13,%rax,8), %rbx
    vpinsrq $3, %rbx, %xmm6, %xmm6
    vinserti128 $1, %xmm6, %ymm6, %ymm6

    /* Compare sorted[mid] >= key */
    vpcmpgtq %ymm0, %ymm6, %ymm7  /* sorted[mid] > key */
    vpcmpeqq %ymm0, %ymm6, %ymm8  /* sorted[mid] == key */
    vpor    %ymm8, %ymm7, %ymm7   /* sorted[mid] >= key */

    /* Blend: if sorted[mid] >= key, high = mid; else low = mid + 1 */
    /* For high update: where condition is true, use mid */
    vblendvpd %ymm7, %ymm4, %ymm2, %ymm2  /* high = blend(high, mid, mask) */

    /* For low update: where condition is false, use mid + 1 */
    vpaddq  .L_one, %ymm4, %ymm9  /* mid + 1 */
    vpxor   %ymm7, %ymm10, %ymm10
    vpcmpeqq %ymm10, %ymm10, %ymm10  /* all 1s */
    vpxor   %ymm7, %ymm10, %ymm10    /* ~mask */
    vblendvpd %ymm10, %ymm9, %ymm1, %ymm1  /* low = blend(low, mid+1, ~mask) */

    jmp     .L_binsearch_vec

.L_binsearch_done_vec:
    /* Result is in low (ymm1) */
    vmovdqu %ymm1, (%r8)        /* store 4 results */

    /* Advance pointers */
    addq    $32, %r15           /* keys += 4 */
    addq    $32, %r8            /* idx += 4 */
    decq    %rbp
    jne     .L_vec_loop

.L_scalar_remainder:
    /* Handle remaining 1-3 keys */
    movq    %r14, %rbp
    andq    $3, %rbp
    jz      .L_done

.L_scalar_loop:
    /* Scalar binary search for one key */
    movq    (%r15), %rdi        /* key */
    xorq    %rax, %rax          /* low = 0 */
    movq    %r12, %rdx          /* high = n */

.L_binsearch_scalar:
    cmpq    %rdx, %rax
    jge     .L_binsearch_done_scalar
    leaq    (%rax,%rdx), %rcx
    shrq    $1, %rcx            /* mid = (low + high) / 2 */
    movq    (%r13,%rcx,8), %rbx /* sorted[mid] */
    cmpq    %rdi, %rbx
    jge     .L_high_update
    /* sorted[mid] < key: low = mid + 1 */
    leaq    1(%rcx), %rax
    jmp     .L_binsearch_scalar

.L_high_update:
    /* sorted[mid] >= key: high = mid */
    movq    %rcx, %rdx
    jmp     .L_binsearch_scalar

.L_binsearch_done_scalar:
    movq    %rax, (%r8)         /* store result */

    addq    $8, %r15
    addq    $8, %r8
    decq    %rbp
    jne     .L_scalar_loop

.L_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.align 32
.L_one:
    .quad 1, 1, 1, 1

.size lower_bound, .-lower_bound
