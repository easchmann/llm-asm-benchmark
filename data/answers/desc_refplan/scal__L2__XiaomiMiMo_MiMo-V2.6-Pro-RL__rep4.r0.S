/*
 * void scal(long n, double a, double *x);
 *
 *   System V AMD64:  n in rdi, a in xmm0, x in rsi
 *   Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 *
 *   Plan: process 4 doubles at a time with 256-bit AVX vectors,
 *   then handle the remaining 0..3 elements with scalar SSE2/AVX
 *   operations.  Only caller-saved registers are used; no stack.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n & -4: end of the vector part     */
    xorl    %ecx, %ecx             /* i = 0                                    */

    vbroadcastsd %xmm0, %ymm0      /* ymm0 = [a a a a]; low lane still holds a */

    testq   %rax, %rax
    jz      .Lscalar               /* n = 1, 2 or 3: scalar loop only          */

    .p2align 4
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1   /* load x[i..i+3], unaligned is fine        */
    vmulpd  %ymm0, %ymm1, %ymm1    /* multiply by a in all four lanes          */
    vmovupd %ymm1, (%rsi,%rcx,8)   /* store back in place                      */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector

.Lscalar:                          /* tail: 0..3 leftover elements             */
    cmpq    %rdi, %rcx
    jge     .Ldone

    .p2align 4
.Lloop1:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1    /* xmm0's low lane is still a               */
    vmovsd  %xmm1, (%rsi,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
