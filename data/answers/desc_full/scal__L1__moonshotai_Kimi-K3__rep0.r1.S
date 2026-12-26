/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   n : %rdi
 *   a : %xmm0
 *   x : %rsi
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 */
    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret                       # n <= 0: nothing to do

    # Broadcast a into all four lanes of %ymm1.
    # %ymm1/%xmm1 are never overwritten below, so 'a' survives
    # for both the vector loop and the scalar tail.
    vmovddup    %xmm0, %xmm1                    # %xmm1 = (a, a)
    vinsertf128 $1, %xmm1, %ymm1, %ymm1         # %ymm1 = (a, a, a, a)

    # Number of elements handled by the 4-wide loop: n & ~3
    movq    %rdi, %rcx
    andq    $-4, %rcx

    xorl    %eax, %eax                  # i = 0
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2        # load  x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # a * x[i..i+3]
    vmovupd %ymm2, (%rsi,%rax,8)        # store x[i..i+3]
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lloop1:                                # remaining n & 3 elements
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         # low lane of %xmm1 still holds a
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
.Lret:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
