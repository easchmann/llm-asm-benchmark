/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V AMD64 ABI: n in rsi, a in xmm0, x in rdx, y in rcx */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* Save scalar a to red zone for broadcast */
    movsd   (%rsp), %xmm0

    /* Compute remainder: n % 4 */
    mov     %rsi, %r8
    and     $3, %r8

    /* Handle remainder with scalar ops */
    test    %r8, %r8
    jz      .Lvec_loop

.Lscalar_loop:
    /* Load x[i] */
    movsd   (%rdx), %xmm1
    /* Multiply by a */
    mulsd   (%rsp), %xmm1
    /* Load y[i] */
    movsd   (%rcx), %xmm2
    /* Add */
    addsd   %xmm1, %xmm2
    /* Store result */
    movsd   %xmm2, (%rcx)
    /* Advance pointers */
    add     $8, %rdx
    add     $8, %rcx
    /* Decrement */
    dec     %r8
    jnz     .Lscalar_loop

.Lvec_loop:
    /* Adjust n by subtracting remainder */
    sub     %r8, %rsi

    /* Check if we have at least 4 elements */
    cmp     $4, %rsi
    jl      .Ldone

    /* Broadcast a to ymm0 */
    vbroadcastsd (%rsp), %ymm0

.Lmain_loop:
    /* Load 4 doubles from x */
    vmovupd (%rdx), %ymm1
    /* Load 4 doubles from y */
    vmovupd (%rcx), %ymm2
    /* ymm1 = ymm1 * a */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* ymm2 = ymm2 + ymm1 */
    vaddpd  %ymm1, %ymm2, %ymm2
    /* Store result */
    vmovupd %ymm2, (%rcx)
    /* Advance pointers by 32 bytes (4 * 8) */
    add     $32, %rdx
    add     $32, %rcx
    /* Decrement count by 4 */
    sub     $4, %rsi
    /* Check if we still have at least 4 elements */
    cmp     $4, %rsi
    jge     .Lmain_loop

.Ldone:
    ret

    .size axpy, .-axpy
