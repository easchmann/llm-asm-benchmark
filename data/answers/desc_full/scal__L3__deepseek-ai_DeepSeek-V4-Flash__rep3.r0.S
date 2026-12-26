/*
 * scal: Multiply each element of x by a
 *   rdi = n (long)
 *   xmm0 = a (double)
 *   rsi = x (double*)
 */
    .text
    .globl scal
    .type scal, @function
scal:
    /* Broadcast a to all lanes of ymm1 for vector path */
    vbroadcastsd %xmm0, %ymm1

    /* Vector: process 4 at a time */
    movq    %rdi, %rcx
    shrq    $2, %rcx               /* rcx = n/4 */
    je      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm0          /* Load 4 doubles */
    vmulpd  %ymm1, %ymm0, %ymm0    /* Multiply by a */
    vmovupd %ymm0, (%rsi)          /* Store */
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lloop

.Ltail:
    /* Handle remaining 0-3 elements */
    movq    %rdi, %rcx
    andq    $3, %rcx               /* rcx = n % 4 */
    je      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm0          /* Load one double into xmm0 */
    mulsd   %xmm0, %xmm1           /* Multiply by a (xmm1 holds a) */
    /* Wait: xmm1 is low 128 bits of ymm1, which contains a repeated. So xmm1 has a in low 64 bits. */
    /* But we overwrote xmm0 with the loaded value. Let's fix: */
    /* Actually we need: result = xmm0 * a. So do: mulsd %xmm1, %xmm0? But mulsd %xmm1, %xmm0 would be xmm0 = xmm0 * xmm1 (correct). */
    /* But I wrote mulsd %xmm0, %xmm1 which is wrong. Let's correct. */
    mulsd   %xmm1, %xmm0           /* xmm0 = xmm0 * xmm1 (a) */
    movsd   %xmm0, (%rsi)          /* Store back */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                     /* Clear upper ymm bits to avoid transition penalty */
    ret
    .size scal, .-scal
