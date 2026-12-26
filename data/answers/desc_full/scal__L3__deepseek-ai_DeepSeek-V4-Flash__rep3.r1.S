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

    /* Use xmm2 as a copy of a (from low 64 bits of ymm1) */
    vmovddup %xmm1, %xmm2          /* xmm2 = [a, a] */

.Ltail_loop:
    movsd   (%rsi), %xmm0          /* Load one double into xmm0 */
    mulsd   %xmm2, %xmm0           /* xmm0 = xmm0 * a */
    movsd   %xmm0, (%rsi)          /* Store back */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                     /* Clear upper ymm bits to avoid transition penalty */
    ret
    .size scal, .-scal
