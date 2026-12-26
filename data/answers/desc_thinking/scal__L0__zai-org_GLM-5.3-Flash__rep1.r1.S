    .text
    .globl  scal
    .type   scal, @function

/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   rdi  = n        (long)
 *   xmm0 = a        (double, low 64 bits)
 *   rsi  = x        (double *)
 *
 * Multiplies each element of x[0..n-1] by a, in place.
 * Uses AVX (256-bit) for the main loop, scalar SSE for the tail.
 */
scal:
    /* Broadcast the scalar a to all lanes.
       (VBROADCASTSD needs a memory source operand, so build the
       broadcasts with VMOVDDUP / VINSERTF128 instead.) */
    vmovddup        %xmm0, %xmm2              /* xmm2 = {a, a}       */
    vinsertf128     $1, %xmm2, %ymm2, %ymm1   /* ymm1 = {a, a, a, a} */

    /* Number of elements processed by the vector loop: n4 = n & ~3 */
    movq    %rdi, %r8
    andq    $-4, %r8
    xorl    %eax, %eax
    testq   %r8, %r8
    jz      .Lscalar_part

    /* Main vector loop: 4 doubles per iteration. */
.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvec_loop

    /* Tail: handle the remaining 0..3 elements one at a time. */
.Lscalar_part:
    leaq    (%rsi,%r8,8), %rsi              /* pointer to the tail   */
    movq    %rdi, %rcx
    subq    %r8, %rcx                       /* number of tail elems  */
    testq   %rcx, %rcx
    jz      .Ldone
.Lscalar_loop:
    vmulsd  (%rsi), %xmm2, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
