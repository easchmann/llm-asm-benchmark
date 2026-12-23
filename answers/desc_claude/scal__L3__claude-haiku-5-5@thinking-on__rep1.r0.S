/* void scal(long n, double a, double *x)
 * Multiplies x[0..n-1] by a, in place.
 * System V AMD64: n in %rdi, a in %xmm0, x in %rsi.
 * Uses SSE2 only. Unrolled by 8 with packed mulpd, then a scalar tail. */

    .text
    .globl scal
    .type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    unpcklpd %xmm0, %xmm0           /* broadcast a into both lanes */

    movq    %rdi, %rcx              /* rcx = n */
    xorq    %rax, %rax              /* rax = i */
    movq    %rcx, %r8
    andq    $-8, %r8                /* r8 = n rounded down to a multiple of 8 */

.Lmain:
    cmpq    %r8, %rax
    jae     .Lrem
    movupd  (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    movupd  32(%rsi,%rax,8), %xmm3
    movupd  48(%rsi,%rax,8), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, (%rsi,%rax,8)
    movupd  %xmm2, 16(%rsi,%rax,8)
    movupd  %xmm3, 32(%rsi,%rax,8)
    movupd  %xmm4, 48(%rsi,%rax,8)
    addq    $8, %rax
    jmp     .Lmain

.Lrem:
    cmpq    %rcx, %rax
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lrem

.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
