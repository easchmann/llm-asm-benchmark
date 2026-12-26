    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* Arguments (System V AMD64 ABI):
       rdi = n (number of elements)
       xmm0 = a (scalar multiplier)
       rsi = x (pointer to input array)
       rdx = y (pointer to result array, input/output)
    */

    /* Broadcast the scalar 'a' (low 64 bits of xmm0) across all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute n % 4 to check for remainder */
    movq %rdi, %r9
    andq $3, %r9
    jnz .Ltail_scalar
    jmp .Lmain_avx2

.Ltail_scalar:
    /* First, save the real n. We'll process remainder elements using a scalar
       loop that iterates r9 times (r9 = n % 4), then fall into main loop with
       the remaining elements removed from n. Adjust pointers and n accordingly. */
    subq %r9, %rdi          /* reduce n so that n is now divisible by 4 */

    /* If n becomes 0 after subtracting remainder, we just do the scalar tail and return */
    testq %rdi, %rdi
    jz .Ltail_only

    /* Otherwise fall through to process remainder first, then main loop */
    /* Save n and r9 on stack if needed? We'll just use r9 as loop counter, then jump to main. */

.Ltail_only:
    /* Process remaining elements (r9 of them) using scalar multiplication */
    /* But we need a scalar broadcast of 'a'. Since ymm0 has 'a' broadcast to all 4 lanes,
       the low 64 bits of xmm0 also have 'a' since ymm0 low half is xmm0. */
    movsd %xmm0, %xmm2       /* xmm2 = a (replicated to both halves of xmm2) */
    unpcklpd %xmm2, %xmm2    /* broadcast low lane of xmm2 to both halves */

.Lloop_tail:
    movsd (%rsi), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Lloop_tail

    /* If there are more elements to process (the main loop portion), continue */
    testq %rdi, %rdi
    jz .Ldone
    /* Fall through to main loop */

.Lmain_avx2:
    /* n (in rdi) is divisible by 4. Loop processes 4 doubles at a time (32 bytes). */
    shrq $2, %rdi

.Lloop_ymm:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, (%rdx), %ymm3
    vmovupd %ymm3, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lloop_ymm

.Ldone:
    ret

    .size axpy, .-axpy
