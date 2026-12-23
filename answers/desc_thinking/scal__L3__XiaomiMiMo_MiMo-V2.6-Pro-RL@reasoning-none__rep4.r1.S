    .text
    .globl scal
    .type scal, @function
scal:
    /* Arguments:
       rdi = n (long)
       xmm0 = a (double)
       rsi = x (double *)
    */

    /* Move n to rcx to use as a loop counter */
    movq    %rdi, %rcx

    /* Broadcast the scalar 'a' into all four lanes of ymm2.
       vmovddup ymm form requires an AVX machine; we build ymm2
       from xmm0 with two instructions:
         - vbroadcastsd  broadcasts the low 64 bits of xmm0 into all
           four 64-bit lanes of ymm2.  (Simpler and valid AVX.)
    */
    vbroadcastsd %xmm0, %ymm2

    /* Check if we can process 4 doubles at a time */
    cmpq    $4, %rdi
    jl      .L_scalar_remainder

.L_vector_loop:
    /* Load 4 doubles from x into ymm1 */
    vmovupd (%rsi), %ymm1

    /* Multiply by 'a' */
    vmulpd  %ymm2, %ymm1, %ymm1

    /* Store result back to x */
    vmovupd %ymm1, (%rsi)

    /* Advance pointer and decrement counter */
    addq    $32, %rsi
    subq    $4, %rcx

    /* Check if 4 or more elements remain */
    cmpq    $4, %rcx
    jge     .L_vector_loop

    /* If counter is 0, we are done */
    testq   %rcx, %rcx
    jz      .L_done

.L_scalar_remainder:
    /* Process remaining elements one by one using SSE2 */
    /* Load 1 double into xmm1 */
    movsd   (%rsi), %xmm1

    /* Multiply by 'a' (stored in xmm0) */
    mulsd   %xmm0, %xmm1

    /* Store result */
    movsd   %xmm1, (%rsi)

    /* Advance pointer and decrement counter */
    addq    $8, %rsi
    decq    %rcx

    /* Loop if counter > 0 */
    jnz     .L_scalar_remainder

.L_done:
    /* Zero out upper ymm registers to avoid performance penalties on older CPUs */
    vzeroupper
    ret

    .size scal, .-scal
