/* jacobi1d(long tsteps, long n, double *A, double *B)  -- System V, x86-64 */

        .macro  sweep src, dst
        /* pointers: p_src = S + 32j (src[i-1] of block j), p_dst = D + 8 + 32j (dst[i]) */
        movq    \src, %r8
        leaq    8(\dst), %r9
        movq    %rbx, %r10                 /* q vector blocks */
        testq   %r10, %r10
        jz      2f
        .p2align 4
1:      vmovupd (%r8), %ymm0               /* src[i-1 .. i+2] */
        vmovupd 8(%r8), %ymm1              /* src[i   .. i+3] */
        vmovupd 16(%r8), %ymm2             /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm3        /* src[i-1] + src[i]        */
        vaddpd  %ymm2, %ymm3, %ymm3        /* (..)     + src[i+1]      */
        vdivpd  %ymm4, %ymm3, %ymm3        /* / 3.0                    */
        vmovupd %ymm3, (%r9)               /* dst[i .. i+3]            */
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     1b
2:      /* scalar tail: r = m & 3 elements */
        movq    %r15, %r11
        andq    $3, %r11
        jz      4f
        .p2align 4
3:      vmovsd  (%r8), %xmm0
        vmovsd  8(%r8), %xmm1
        vmovsd  16(%r8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vdivsd  .Lthree(%rip), %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     3b
4:
        .endm

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        cmpq    $3, %rsi                   /* n < 3  -> no interior points */
        jl      .Ldone
        cmpq    $1, %rdi                   /* tsteps < 1 -> nothing to do  */
        jl      .Ldone

        movq    %rdi, %r12                 /* tsteps                       */
        movq    %rdx, %r13                 /* A                            */
        movq    %rcx, %r14                 /* B                            */
        leaq    -2(%rsi), %r15             /* m = n - 2                    */
        movq    %r15, %rbx                 /* q = m >> 2                   */
        shrq    $2, %rbx

        vbroadcastsd .Lthree(%rip), %ymm4

        .p2align 4
.Ltloop:
        sweep   %r13, %r14                 /* B[i] = f(A)  for i = 1..n-2 */
        sweep   %r14, %r13                 /* A[i] = f(B)  for i = 1..n-2 */
        decq    %r12
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthree:
        .double 3.0
