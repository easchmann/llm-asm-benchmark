    .text
    .globl axpy
    .type axpy, @function
    .p2align 4
axpy:
    /* System V: n = rdi, x = rsi, y = rdx, a = xmm0 */

    /* ymm0 = [a, a, a, a]; its low lane stays a for the scalar part */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n & ~3 : number of elements handled 4 at a time */
    movq %rdi, %rax
    andq $-4, %rax

    /* rcx = i = 0 */
    xorl %ecx, %ecx

    /* vector part: y[i..i+3] += a * x[i..i+3] */
    testq %rax, %rax
    jz .Lscalar
    .p2align 4
.Lvloop:
    vmovupd (%rsi,%rcx,8), %ymm1      /* ymm1 = x[i..i+3] */
    vmulpd %ymm0, %ymm1, %ymm1        /* ymm1 = a * x[i..i+3] */
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1/* ymm1 = y[i..i+3] + a*x[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)      /* store back to y */
    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvloop

.Lscalar:
    /* scalar part: i = rcx .. n-1 (tail, or everything when n < 4) */
    cmpq %rdi, %rcx
    jae .Ldone
.Lsloop:
    vmovsd (%rsi,%rcx,8), %xmm1       /* xmm1 = x[i] */
    vmulsd %xmm0, %xmm1, %xmm1        /* xmm1 = a * x[i] */
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1/* xmm1 = y[i] + a*x[i] */
    vmovsd %xmm1, (%rdx,%rcx,8)       /* store back to y[i] */
    addq $1, %rcx
    cmpq %rdi, %rcx
    jb .Lsloop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
