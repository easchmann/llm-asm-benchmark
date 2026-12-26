/*  void axpy(long n, double a, const double *x, double *y)
 *
 *  System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 *  y[i] += a * x[i]  for i = 0 .. n-1, done in place.
 *  Only caller-saved registers are used; the stack is never touched.
 */

    .text
    .globl axpy
    .type axpy, @function
    .align 16
axpy:
    /* ymm0 = a replicated in all four 64-bit lanes.  The low lane is still
       'a' and is reused by the scalar tail.  (AVX2 register form.) */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n & ~3  ->  number of elements handled by the vector loop */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* rcx = i = 0 */
    xorl    %ecx, %ecx

    testq   %rax, %rax
    jle     .Lscalar            /* n < 4: nothing for the vector loop */

    /* ---- vector part: 4 doubles per iteration ------------------------- */
    .align 16
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1        /* x[i .. i+3]                */
    vmulpd  %ymm0, %ymm1, %ymm1         /* a * x[i .. i+3]            */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* + y[i .. i+3]              */
    vmovupd %ymm1, (%rdx,%rcx,8)        /* y[i .. i+3] = result       */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector

    /* ---- scalar tail: the remaining n % 4 elements ------------------- */
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        /* x[i]                       */
    vmulsd  %xmm0, %xmm1, %xmm1         /* a * x[i]                   */
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 /* + y[i]                     */
    vmovsd  %xmm1, (%rdx,%rcx,8)        /* y[i] = result              */
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
