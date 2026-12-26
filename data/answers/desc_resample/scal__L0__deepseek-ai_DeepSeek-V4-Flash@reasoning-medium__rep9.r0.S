/* scal: void scal(long n, double a, double *x)
   x[i] = a * x[i] for i in [0, n) */

.text
.globl scal
.type scal, @function
scal:
    /* System V: rdi = n, xmm0 = a, rsi = x */
    testq %rdi, %rdi
    jle .Ldone                /* n <= 0 – should not happen, but safe */

    /* Broadcast a to all 4 double lanes in ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* End pointer = x + 8*n */
    leaq (%rsi,%rdi,8), %r8

    /* Limit for vector loop: process 4 doubles (32 bytes) at a time */
    leaq -32(%r8), %r9        /* r9 = end - 32 */
    cmpq %r9, %rsi
    ja  .Ltail                /* if x > r9 → fewer than 4 elements left */

.Lloop:
    /* Load 4 doubles, multiply, store back */
    vmovupd (%rsi), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    cmpq %r9, %rsi
    jbe .Lloop

.Ltail:
    /* Scalar loop for remaining elements */
    cmpq %r8, %rsi
    jae .Ldone
.Ltail_loop:
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2       /* xmm0 still holds original a */
    movsd %xmm2, (%rsi)
    addq $8, %rsi
    cmpq %r8, %rsi
    jb  .Ltail_loop

.Ldone:
    vzeroupper               /* clean upper parts of ymm registers */
    ret
.size scal, .-scal
