    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* Arguments: rdi = n,  xmm0 = a,  rsi = x,  rdx = y */

    /* Broadcast 'a' into all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute n % 4 as remainder count */
    movq %rdi, %r9
    andq $3, %r9
    jnz .Ltail_scalar
    jmp .Lmain_avx2

.Ltail_scalar:
    /* Reduce n so it is divisible by 4 */
    subq %r9, %rdi          /* rdi = n - remainder */

    /* Scalar broadcast of 'a' for tail processing */
    /* Low 64 bits of ymm0 (=xmm0) already hold 'a' */
    movsd %xmm0, %xmm2

.Lloop_tail:
    movsd (%rsi), %xmm1
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Lloop_tail

    /* If no more elements to process, end */
    testq %rdi, %rdi
    jz .Ldone
    /* Otherwise fall through to main loop */

.Lmain_avx2:
    /* n (rdi) is divisible by 4. Process 4 doubles at a time (32 bytes). */
    shrq $2, %rdi

.Lloop_ymm:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lloop_ymm

.Ldone:
    ret

    .size axpy, .-axpy
