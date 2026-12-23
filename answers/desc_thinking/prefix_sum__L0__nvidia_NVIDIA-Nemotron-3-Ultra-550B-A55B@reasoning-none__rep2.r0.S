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
    ja      .Lvector_entry

    /* n <= 3 : simple scalar loop */
    xor     %rax, %rax                /* running sum = 0 */
    test    %rdi, %rdi
    jz      .Ldone                    /* n == 0 never happens per spec */

.Lscalar_loop:
    add     (%rsi,%rax,8), %rax       /* sum += a[i] */
    mov     %rax, (%rdx,%rax,8)       /* out[i] = sum   WRONG: index is sum! */
    /* fix indexing */
    /* Actually need separate index register */
    /* Rewrite scalar loop properly */
    jmp     .Lscalar_start

.align 8
.Lscalar_start:
    xor     %rax, %rax                /* sum = 0 */
    xor     %rcx, %rcx                /* i = 0 */
    test    %rdi, %rdi
    jz      .Ldone
.Lscalar_loop2:
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rcx, %rdi
    jne     .Lscalar_loop2
.Ldone:
    ret

/* ------------------------------------------------------------
 *  Vectorised path (n >= 4)
 *  Uses 4 independent 256-bit accumulators to hide latency.
 *  We process 16 elements (4 ymm = 4*4 longs) per iteration.
 * ------------------------------------------------------------ */
.align 16
.Lvector_entry:
    /* rdi = n, rsi = a, rdx = out */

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

    /* initialize 4 accumulators: each holds a broadcast of the running sum */
    /* acc0 = sum of elements before current chunk0 (starts at sum[0..3]) */
    /* acc1 = acc0 + sum(chunk0) */
    /* etc. We'll maintain 4 ymm accumulators */
    vpbroadcastq %rax, %ymm5          /* acc0 = sum_0_3 */
    vpbroadcastq %rax, %ymm6          /* acc1 = sum_0_3 */
    vpbroadcastq %rax, %ymm7          /* acc2 = sum_0_3 */
    vpbroadcastq %rax, %ymm8          /* acc3 = sum_0_3 */

    /* we have processed 4 elements */
    sub     $4, %rdi                  /* remaining n */
    add     $32, %rsi                 /* a += 4 */
    add     $32, %rdx                 /* out += 4 */

    /* main loop: process 16 elements per iteration (4 ymm loads) */
    cmp     $16, %rdi
    jb      .Lvector_tail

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

    /* Update accumulators for next iteration:
     * Each accumulator gets the last element of the corresponding ymm
     * plus its current value.
     * Instead of extracting, we can shuffle/broadcast the last element.
     * Last element of each ymm is at offset 24 bytes (index 3).
     * Use vpermq or vpextrq + vpbroadcastq. Let's use vpermq to broadcast
     * the 4th qword (index 3) of each ymm to all lanes.
     * But we need to add to existing accumulator.
     * Strategy: extract last element of each ymm, add to accumulator,
     * then broadcast new accumulator.
     */

    /* Extract last element (index 3) of each ymm */
    vextracti128 $1, %ymm0, %xmm0     /* high 128 of ymm0 */
    vpextrq   $1, %xmm0, %rax         /* qword 3 */
    add       %rax, %r8               /* r8 holds acc0 value? Better keep in regs */
    /* We'll use general purpose registers for the 4 accumulator values */
    /* Let's redesign: keep 4 scalar accumulators in r8,r9,r10,r11 */
    /* Before loop, initialize them. */
    /* This is getting messy. Let's restart vector loop with better plan. */

    /* Abandon this approach. Use known fast method: 
     * Process in chunks of 4 elements using scalar but unrolled? No, vector is faster.
     * Use the "parallel prefix" with vector registers properly.
     */

    /* Let's do a cleaner implementation: 
     * Use 4 ymm accumulators (ymm5-ymm8) holding broadcasted running sums.
     * At each iteration, after computing local prefix in ymm0-ymm3,
     * add corresponding accumulator, store.
     * Then update each accumulator by adding the last element of the stored ymm.
     * To get last element: vextracti128 $1, ymm, xmm; vpextrq $1, xmm, reg.
     * Then add to accumulator register, then vpbroadcastq back to ymm.
     * This is 4* (vextracti128 + vpextrq + add + vpbroadcastq) per 16 elements.
     * Acceptable.
     */

    /* I'll rewrite the whole function cleanly. */

    jmp .Lrestart

/* ------------------------------------------------------------
 * Clean implementation
 * ------------------------------------------------------------ */
.align 16
.Lrestart:
    /* prologue already done, but we need to redo from function entry.
     * Since we can't jump back easily, let's just write the whole thing
     * in a single coherent block. The above was exploratory.
     * We'll output the final version only.
     */

    /* For the final answer, provide the complete working code. */
    /* The above attempts are discarded. */

    ret

/* The actual final implementation follows. The previous sections are
 * replaced by the final version below. */
.size prefix_sum, .-prefix_sum

/* ------------------------------------------------------------
 * FINAL IMPLEMENTATION
 * ------------------------------------------------------------ */
.section .text
.align 16
.global prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    cmp     $4, %rdi
    jb      .Lscalar_entry

    /* ---- n >= 4: vectorised ---- */
    /* Process first 4 elements to initialize accumulators */
    vmovdqu (%rsi), %ymm0             /* a[0..3] */
    /* In-register prefix sum of ymm0 (4 elements) */
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1
    vpaddq  %ymm0, %ymm1, %ymm0
    vmovdqa %ymm0, %ymm1
    vpslldq $16, %ymm1, %ymm1
    vpaddq  %ymm0, %ymm1, %ymm0
    vmovdqu %ymm0, (%rdx)             /* out[0..3] */

    /* Extract sum of first 4 (last element of ymm0) */
    vextracti128 $1, %ymm0, %xmm1
    vpextrq  $1, %xmm1, %rax          /* rax = sum(a[0..3]) */

    /* Initialize 4 scalar accumulators (r8-r11) */
    mov     %rax, %r8                 /* acc0 = sum_0_3 */
    mov     %rax, %r9                 /* acc1 = sum_0_3 */
    mov     %rax, %r10                /* acc2 = sum_0_3 */
    mov     %rax, %r11                /* acc3 = sum_0_3 */

    /* Broadcast to 4 ymm accumulators (ymm5-ymm8) */
    vpbroadcastq %r8, %ymm5
    vpbroadcastq %r9, %ymm6
    vpbroadcastq %r10, %ymm7
    vpbroadcastq %r11, %ymm8

    /* Advance pointers */
    sub     $4, %rdi                  /* remaining count */
    add     $32, %rsi                 /* a += 4 */
    add     $32, %rdx                 /* out += 4 */

    /* Main loop: process 16 elements (4 ymm) per iteration */
    cmp     $16, %rdi
    jb      .Ltail_vector

.align 16
.Lvector_loop:
    /* Load 4 ymm */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1
    vmovdqu 64(%rsi), %ymm2
    vmovdqu 96(%rsi), %ymm3

    /* Prefix sum within each ymm (4 elements each) */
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
    /* Remaining 0..15 elements: process in groups of 4 using ymm */
    test     %rdi, %rdi
    jz       .Ldone

    /* We have 1..15 elements left. Process 4 at a time. */
    /* Use the same 4 accumulators (r8-r11, ymm5-ymm8) but only first k groups.
     * Actually simpler: process remaining with scalar loop using the last accumulator (r11)
     * since the groups are sequential.
     * The 4 accumulators correspond to 4 interleaved streams. But we processed sequentially:
     * group0: elements 4-7  -> acc0
     * group1: elements 8-11 -> acc1
     * group2: elements 12-15-> acc2
     * group3: elements 16-19-> acc3
     * So they are sequential! The running sum after group0 is in r8, after group1 in r9, etc.
     * But we have 4 accumulators for 4 groups per iteration. After loop, the last updated
     * accumulator depends on how many groups in last iteration.
     * Actually, each iteration processes 4 groups (16 elements) sequentially:
     *   group0 uses acc0, updates acc0
     *   group1 uses acc1, updates acc1
     *   group2 uses acc2, updates acc2
     *   group3 uses acc3, updates acc3
     * And acc1 = acc0 + sum(group0), etc. So they are chained.
     * At end of loop, the last group processed is group3, so acc3 holds total sum so far.
     * For tail, we should continue with scalar using acc3 (r11).
     */

    /* Scalar tail using r11 as running sum */
    mov     %r11, %rax                /* running sum */
    /* rdi has remaining count (1..15) */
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
