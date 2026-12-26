/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   repeat tsteps times:
 *       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * SysV args:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Both halves of each time step are executed by the same code: the roles of
 * the two arrays are simply swapped between them (they alternate A->B, B->A).
 * Elements 0 and n-1 are never written, so the boundary values stay fixed.
 *
 * Inner loop: 4 doubles per step with AVX.  The element-wise expression is
 * evaluated as ((src[i-1] + src[i]) + src[i+1]) / 3, i.e. in the same order as
 * the scalar source formulation, and the division is a true IEEE division by
 * 3.0 (not a reciprocal multiply), so every produced value is bit-identical
 * to the reference computation.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        cmpq    $3, %rsi                /* nothing to do if n < 3      */
        jl      .Ldone
        testq   %rdi, %rdi              /* nothing to do if tsteps<=0  */
        jle     .Ldone

        leaq    (%rdi,%rdi), %rdi       /* run 2 * tsteps passes       */
        movq    %rdx, %r8               /* source      of pass 0 = A   */
        movq    %rcx, %r9               /* destination of pass 0 = B   */
        vmovapd .LC0(%rip), %ymm8       /* 3.0, 3.0, 3.0, 3.0          */

        /* ---- one sweep: src[1..n-2] -> dst[1..n-2] ---- */
.Lpass:
        movq    %rsi, %r10
        subq    $2, %r10                /* count = n-2 elements to write   */
        movq    %r10, %r11
        shrq    $2, %r10                /* full 4-wide chunks  = count/4   */
        andq    $3, %r11                /* scalar tail         = count%4   */

        leaq    8(%r8), %rdx            /* rdx -> &src[i]  (starts at i=1) */
        leaq    8(%r9), %rcx            /* rcx -> &dst[i]                  */

        testq   %r10, %r10
        je      .Ltail

        .p2align 4
.Lvec:
        vmovupd -8(%rdx), %ymm0         /* src[i-1 .. i+2]                 */
        vmovupd   (%rdx), %ymm1         /* src[i   .. i+3]                 */
        vmovupd  8(%rdx), %ymm2         /* src[i+1 .. i+4]                 */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (src[i-1] + src[i]) + ...       */
        vaddpd   %ymm2, %ymm0, %ymm0    /*                  + src[i+1]     */
        vdivpd   %ymm8, %ymm0, %ymm0    /*                / 3.0            */
        vmovupd  %ymm0, (%rcx)          /* dst[i .. i+3]                   */
        addq     $32, %rdx
        addq     $32, %rcx
        decq     %r10
        jnz      .Lvec

        /* ---- up to 3 leftover elements, scalar (stays in bounds) ---- */
.Ltail:
        testq   %r11, %r11
        jz       .Lnext
.Lscalar:
        vmovsd  -8(%rdx), %xmm0
        vaddsd   (%rdx), %xmm0, %xmm0
        vaddsd  8(%rdx), %xmm0, %xmm0
        vdivsd  .LC1(%rip), %xmm0, %xmm0
        vmovsd   %xmm0, (%rcx)
        addq     $8, %rdx
        addq     $8, %rcx
        decq     %r11
        jnz      .Lscalar

        /* ---- next sweep swaps the roles of the two arrays ---- */
.Lnext:
        xchgq    %r8, %r9
        decq     %rdi
        jnz      .Lpass

        vzeroupper
        ret

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC0:
        .quad   0x4008000000000000      /* 3.0 */
        .quad   0x4008000000000000
        .quad   0x4008000000000000
        .quad   0x4008000000000000
        .p2align 3
.LC1:
        .quad   0x4008000000000000      /* 3.0 */
