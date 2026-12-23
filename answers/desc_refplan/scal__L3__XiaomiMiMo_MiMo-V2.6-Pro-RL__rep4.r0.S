    .text
    .globl scal
    .type scal, @function

/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64:  n in rdi, a in xmm0, x in rsi
 * Computes x[i] = x[i] * a for i = 0 .. n-1, in place.
 */

scal:
    /* Broadcast a into all four 64-bit lanes of ymm0 (lane 0 keeps a). */
    vbroadcastsd %xmm0, %ymm0

    /* rax = end index of the vectorized part: n & ~3 */
    movq        %rdi, %rax
    andq        $-4, %rax

    xorl        %ecx, %ecx              /* i = 0 */

    testq       %rax, %rax
    jz          .Lscalar                /* n < 4: skip the vector loop */

    .p2align 4
.Lvector:
    vmulpd      (%rsi,%rcx,8), %ymm0, %ymm1
    vmovupd     %ymm1, (%rsi,%rcx,8)
    addq        $4, %rcx
    cmpq        %rax, %rcx
    jb          .Lvector

.Lscalar:
    /* Tail: remaining 0..3 elements, one at a time. */
    cmpq        %rdi, %rcx
    jae         .Ldone
    vmulsd      (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd      %xmm1, (%rsi,%rcx,8)
    addq        $1, %rcx
    jmp         .Lscalar

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
