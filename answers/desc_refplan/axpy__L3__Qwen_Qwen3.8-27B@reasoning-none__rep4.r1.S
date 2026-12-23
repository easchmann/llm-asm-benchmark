/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   xmm0 = a
 *
 * y[i] = y[i] + a * x[i] for i = 0..n-1
 */

    .globl axpy
    .text
    .p2align 4
axpy:
    movq    rax, rdi              /* rax = n */
    andq    rax, $-4              /* rax = n & -4 (multiple of 4, end of vector part) */
    testq   rax, rax
    jz      Lscalar_start         /* if no vector part, skip to scalar */

    movq    rcx, rsi              /* rcx = pointer to x (current x position) */
    movq    rsi, rdx              /* rsi = pointer to y (current y position) */

    vmovddup ymm0, xmm0           /* ymm0 = [a, a, a, a] broadcast */

Lvec_loop:
    vmulpd   ymm1, ymm0, YMMWORD PTR [rcx]    /* ymm1 = a * x[i..i+3] */
    vaddpd   ymm1, ymm1, YMMWORD PTR [rsi]    /* ymm1 = ymm1 + y[i..i+3] */
    vmovupd  YMMWORD PTR [rsi], ymm1           /* store back to y[i..i+3] */
    addq     rcx, $32                          /* advance x by 4 doubles (32 bytes) */
    addq     rsi, $32                          /* advance y by 4 doubles (32 bytes) */
    subq     rax, $4                           /* decrement count by 4 */
    cmpq     rax, $4
    jae      Lvec_loop

Lscalar_start:
    /* rax was n & -4, now reduced to (n&-4) % 4 after loop... actually:
       The loop decrements rax by 4 until rax < 4. But we want the remaining count.
       Actually, let's just compute n % 4 directly. rdi still has n.
    */
    movq    rax, rdi
    andq    rax, $3                  /* rax = n % 4 */
    testq   rax, rax
    jz      Ldone

Lscalar_loop:
    vmulsd   ymm1, ymm0, YMMWORD PTR [rcx]    /* ymm1 = a * x[i] */
    vaddsd   ymm1, ymm1, YMMWORD PTR [rsi]    /* ymm1 = ymm1 + y[i] */
    vmovsd   YMMWORD PTR [rsi], ymm1           /* store back to y[i] */
    addq     rcx, $8
    addq     rsi, $8
    decq     rax
    jnz      Lscalar_loop

Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",%progbits
