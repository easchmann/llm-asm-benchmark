/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V AMD64 ABI: n in rsi, a in xmm0, x in rdx, y in rcx */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* Save scalar a to red zone for broadcast */
    movsd   [rsp], xmm0

    /* Compute remainder: n % 4 */
    mov     r8, rsi
    and     r8, 3

    /* Handle remainder with scalar ops */
    test    r8, r8
    jz      .Lvec_loop

.Lscalar_loop:
    /* Load x[i] */
    movsd   xmm1, [rdx]
    /* Multiply by a */
    mulsd   xmm1, [rsp]
    /* Load y[i] */
    movsd   xmm2, [rcx]
    /* Add */
    addsd   xmm2, xmm1
    /* Store result */
    movsd   [rcx], xmm2
    /* Advance pointers */
    add     rdx, 8
    add     rcx, 8
    /* Decrement */
    dec     r8
    jnz     .Lscalar_loop

.Lvec_loop:
    /* Adjust n by subtracting remainder */
    sub     rsi, r8

    /* Check if we have at least 4 elements */
    cmp     rsi, 4
    jl      .Ldone

    /* Broadcast a to ymm0 */
    vbroadcastsd ymm0, [rsp]

.Lmain_loop:
    /* Load 4 doubles from x */
    vmovupd ymm1, [rdx]
    /* Load 4 doubles from y */
    vmovupd ymm2, [rcx]
    /* ymm1 = ymm1 * a */
    vmulpd  ymm1, ymm1, ymm0
    /* ymm2 = ymm2 + ymm1 */
    vaddpd  ymm2, ymm2, ymm1
    /* Store result */
    vmovupd [rcx], ymm2
    /* Advance pointers by 32 bytes (4 * 8) */
    add     rdx, 32
    add     rcx, 32
    /* Decrement count by 4 */
    sub     rsi, 4
    /* Check if we still have at least 4 elements */
    cmp     rsi, 4
    jge     .Lmain_loop

.Ldone:
    ret

    .size axpy, .-axpy
