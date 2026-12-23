/* axpy: y[i] = a*x[i] + y[i] for i in [0, n)
 *
 * System V AMD64 inputs:
 *   %rdi  = n
 *   %xmm0 = a (double)
 *   %rsi  = x
 *   %rdx  = y (in place)
 *
 * Uses only caller-saved registers: rax, rdi, rsi, rdx, xmm0/ymm0, xmm1/ymm1,
 * so no callee-saved state is touched and no stack frame is needed. The only
 * stack usage is an 8-byte slot in the red zone to broadcast the scalar a
 * into ymm0 (AVX1 cannot broadcast from a register, only from memory); this
 * is legal because the function is a leaf and makes no calls.
 */

    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* Compute n mod 4. */
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lvector_setup          /* already a multiple of 4: no prologue */

    /* Strip the remainder: rdi becomes a multiple of 4 and the scalar loop
     * below consumes exactly the stripped elements. If n < 4, rdi becomes 0
     * and the vector stage will be skipped. */
    sub     %rax, %rdi

.Lscalar:
    movsd   (%rsi), %xmm1           /* x[i] */
    mulsd   %xmm0, %xmm1            /* a * x[i] */
    addsd   (%rdx), %xmm1           /* + y[i] */
    movsd   %xmm1, (%rdx)           /* y[i] = result */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lscalar

.Lvector_setup:
    test    %rdi, %rdi              /* nothing left (n < 4 or n mod 4 == 0 */
    jz      .Ldone                  /* consumed everything): skip vectors */

    /* Broadcast a into all four lanes of ymm0 via an 8-byte red-zone slot. */
    movsd   %xmm0, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm0

.Lvector:
    vmovupd (%rsi), %ymm1           /* load x[i..i+3] (unaligned-safe) */
    vmulpd  %ymm0, %ymm1, %ymm1     /* a * x[i..i+3] */
    vaddpd  (%rdx), %ymm1, %ymm1    /* + y[i..i+3] (loaded as memory operand) */
    vmovupd %ymm1, (%rdx)           /* store y[i..i+3] */
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jnz     .Lvector

.Ldone:
    vzeroupper                      /* not required for a leaf, but harmless */
    ret
    .size axpy, .-axpy
