.section .text
.align 16
.global prefix_sum
.type prefix_sum, @function

/*
 * void prefix_sum(long n, const long *a, long *out)
 * System V AMD64 ABI:
 *   n  -> %rdi
 *   a  -> %rsi
 *   out-> %rdx
 */
prefix_sum:
    /* ------------------------------------------------------------
     *  Handle tiny lengths (n = 1 … 3) without touching vector regs
     * ------------------------------------------------------------ */
    cmp     $4, %rdi
    jb      .Lscalar_entry

    /* ------------------------------------------------------------
     *  Vectorised path (n >= 4)
     *  Uses 4 independent 256-bit accumulators to hide latency.
     *  We process 16 elements (4 ymm = 4*4 longs) per iteration.
     * ------------------------------------------------------------ */

    /* ---- load first 4 elements, compute their prefix, store ---- */
    /* This primes the 4 accumulators with the correct starting values */
    vmovdqu (%rsi), %ymm0             /* load a[0..3] */
    /* prefix within ymm0: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1          /* shift left 8 bytes (1 element) */
    vpaddq  %ymm0, %ymm1, %ymm0
    vmovdqa %ymm0, %ymm1
    vpslldq $16, %ymm1, %ymm1         /* shift left 16 bytes (2 elements) */
    vpaddq  %ymm0, %ymm1, %ymm0
    /* now ymm0 holds first 4 prefixes */
    vmovdqu %ymm0, (%rdx)             /* store out[0..3] */

    /* extract last element of ymm0 (sum of first 4) to broadcast */
    vextracti128 $1, %ymm0, %xmm1     /* high 128 bits */
    vpextrq  $1, %xmm1, %rax          /* element 3 (0-indexed) = total sum of first 4 */

    /* initialize 4 scalar accumulators */
    mov     %rax, %r8                 /* acc0 */
    mov     %rax, %r9                 /* acc1 */
    mov     %rax, %r10                /* acc2 */
    mov     %rax, %r11                /* acc3 */

    /* broadcast to 4 ymm accumulators (ymm5-ymm8) */
    vpbroadcastq %r8, %ymm5
    vpbroadcastq %r9, %ymm6
    vpbroadcastq %r10, %ymm7
    vpbroadcastq %r11, %ymm8

    /* we have processed 4 elements */
    sub     $4, %rdi                  /* remaining n */
    add     $32, %rsi                 /* a += 4 */
    add     $32, %rdx                 /* out += 4 */

    /* main loop: process 16 elements per iteration (4 ymm loads) */
    cmp     $16, %rdi
    jb      .Ltail_vector

.align 16
.Lvector_loop:
    /* Load 4 ymm registers (16 elements) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1
    vmovdqu 64(%rsi), %ymm2
    vmovdqu 96(%rsi), %ymm3

    /* In-register prefix sum for each ymm (4 elements each) */
    /* ymm0 */
    vmovdqa %ymm0, %ymm4
    vpslldq $8, %ymm4, %ymm4
    vpaddq  %ymm0, %ymm4, %ymm0
    vmovdqa %ymm0, %ymm4
    vpslldq $16, %ymm4, %ymm4
    vpaddq  %ymm0, %ymm4, %ymm0
    /* ymm1 */
    vmovdqa %ymm1, %ymm4
    vpslldq $8, %ymm4, %ymm4
    vpaddq  %ymm1, %ymm4, %ymm1
    vmovdqa %ymm1, %ymm4
    vpslldq $16, %ymm4, %ymm4
    vpaddq  %ymm1, %ymm4, %ymm1
    /* ymm2 */
    vmovdqa %ymm2, %ymm4
    vpslldq $8, %ymm4, %ymm4
    vpaddq  %ymm2, %ymm4, %ymm2
    vmovdqa %ymm2, %ymm4
    vpslldq $16, %ymm4, %ymm4
    vpaddq  %ymm2, %ymm4, %ymm2
    /* ymm3 */
    vmovdqa %ymm3, %ymm4
    vpslldq $8, %ymm4, %ymm4
    vpaddq  %ymm3, %ymm4, %ymm3
    vmovdqa %ymm3, %ymm4
    vpslldq $16, %ymm4, %ymm4
    vpaddq  %ymm3, %ymm4, %ymm3

    /* Add accumulators */
    vpaddq  %ymm5, %ymm0, %ymm0
    vpaddq  %ymm6, %ymm1, %ymm1
    vpaddq  %ymm7, %ymm2, %ymm2
    vpaddq  %ymm8, %ymm3, %ymm3

    /* Store */
    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    /* Update accumulators: extract last element of each ymm (index 3) */
    /* ymm0 -> acc0 */
    vextracti128 $1, %ymm0, %xmm0
    vpextrq  $1, %xmm0, %rax
    add      %rax, %r8
    vpbroadcastq %r8, %ymm5

    /* ymm1 -> acc1 */
    vextracti128 $1, %ymm1, %xmm0
    vpextrq  $1, %xmm0, %rax
    add      %rax, %r9
    vpbroadcastq %r9, %ymm6

    /* ymm2 -> acc2 */
    vextracti128 $1, %ymm2, %xmm0
    vpextrq  $1, %xmm0, %rax
    add      %rax, %r10
    vpbroadcastq %r10, %ymm7

    /* ymm3 -> acc3 */
    vextracti128 $1, %ymm3, %xmm0
    vpextrq  $1, %xmm0, %rax
    add      %rax, %r11
    vpbroadcastq %r11, %ymm8

    /* Advance pointers */
    add      $128, %rsi
    add      $128, %rdx
    sub      $16, %rdi
    cmp      $16, %rdi
    jae      .Lvector_loop

.Ltail_vector:
    /* Remaining 0..15 elements: process with scalar loop using the last accumulator (r11) */
    test     %rdi, %rdi
    jz       .Ldone

    mov     %r11, %rax                /* running sum = total so far */
.Lscalar_tail:
    mov     (%rsi), %rcx
    add     %rcx, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_tail

.Ldone:
    vzeroupper
    ret

/* ------------------------------------------------------------
 * Scalar entry for n < 4
 * ------------------------------------------------------------ */
.align 8
.Lscalar_entry:
    xor     %rax, %rax                /* sum = 0 */
    xor     %rcx, %rcx                /* i = 0 */
    test    %rdi, %rdi
    jz      .Ldone
.Lscalar_loop:
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rcx, %rdi
    jne     .Lscalar_loop
    jmp     .Ldone

.size prefix_sum, .-prefix_sum
