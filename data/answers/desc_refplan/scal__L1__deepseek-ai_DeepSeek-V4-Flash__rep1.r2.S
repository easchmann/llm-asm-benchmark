/* scal: void scal(long n, double a, double *x) */
    .text
    .globl scal
    .type scal, @function
scal:
    /* Keep n in rdi, x in rsi, a in xmm0 */
    movq    %rdi, %rcx          /* i = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax           /* rax = n & ~3  (vector iteration count) */

    /* Broadcast a to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0   /* a in all 4 double lanes */

    /* Vector loop: while (i < rax) step 4 */
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_done

    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_done:
    /* Scalar loop: while (i < n) step 1 */
    /* We need the scalar a in xmm0; vbroadcastsd left it in the low lane */
    vmovq   %xmm0, %xmm0        /* no-op, low 64 bits already contain a */
    /* Actually just use xmm0 directly; its low 64 bits are a */

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi, %rcx, 8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
