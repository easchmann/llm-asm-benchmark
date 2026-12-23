/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V ABI, GNU assembler (AT&T syntax), SSE2/AVX/AVX2 only.
 *
 * A and B are n x n x n, element (i,j,k) lives at ((i*n)+j)*n + k.
 * Every tstep performs
 *      B(interior) = stencil(A);   A(interior) = stencil(B);
 * with
 *      stencil(x)[i][j][k] = 0.125*(x[i+1][j][k] - 2*x[i][j][k] + x[i-1][j][k])
 *                          + 0.125*(x[i][j+1][k] - 2*x[i][j][k] + x[i][j-1][k])
 *                          + 0.125*(x[i][j][k+1] - 2*x[i][j][k] + x[i][j][k-1])
 *                          + x[i][j][k]
 *
 * Implementation notes:
 *  - the k dimension is contiguous: the inner loop is vectorised with 4-wide
 *    AVX2 packed doubles, the remaining 0..3 elements are done in scalar code;
 *  - the six neighbours are addressed through four index registers
 *      r12 =  n*n , r13 = -n*n , r14 =  n , r15 = -n   (scale 8)
 *    giving the plane/row strides without extra arithmetic;
 *  - only x87/SSE2/AVX/AVX2, no external calls;
 *  - every rounding step happens in exactly the same order as in the C code
 *    (2.0*c and 0.125*x are exact, so using a doubled centre and per
 *     direction scaling is bit-identical with the reference evaluation).
 */

        .text
        .p2align 5
        .globl  heat3d
        .type   heat3d,@function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* 0(%rsp): i counter, 8(%rsp): j counter */

        vbroadcastsd    .LCminus2(%rip), %ymm15   /* -2.0  in all lanes */
        vbroadcastsd    .LCeighth(%rip), %ymm14   /* 0.125 in all lanes */

        /* ---------------- derived loop invariants ----------------------- */
        movq    %rsi, %rbx              /* rbx = n                          */
        imulq   %rsi, %rsi              /* rsi = n*n                        */
        movq    %rsi, %r12              /* r12 =  n*n   (index, plane up)   */
        negq    %rsi
        movq    %rsi, %r13              /* r13 = -n*n   (index, plane down) */
        movq    %rbx, %r14              /* r14 =  n     (index, row up)     */
        movq    %rbx, %r15
        negq    %r15                    /* r15 = -n     (index, row down)   */
        leaq    (%rdi,%rdi), %rbp       /* rbp = 2*tsteps  (number of sweeps)*/
        movq    %rdx, %r8               /* r8 = current source array        */
        movq    %rcx, %r9               /* r9 = current destination array   */
        leaq    -2(%rbx), %rbx          /* rbx = n-2  (interior per line)   */

        .p2align 4
.Lsweep:                                /* one complete interior sweep      */
        leaq    (%r8,%r12,8), %r10      /* &src(1,0,0)  : plane i=1         */
        leaq    (%r9,%r12,8), %r11      /* &dst(1,0,0)  : plane i=1         */
        movq    %rbx, (%rsp)            /* i counter = n-2                  */

        .p2align 4
.Li:
        leaq    (%r10,%r14,8), %rax     /* &src(i,1,0)  : line j=1          */
        leaq    (%r11,%r14,8), %rdx     /* &dst(i,1,0)  : line j=1          */
        movq    %rbx, 8(%rsp)           /* j counter = n-2                  */

        .p2align 4
.Lj:
        leaq    8(%rax), %rsi           /* src(i,j,1)                       */
        leaq    8(%rdx), %rdi           /* dst(i,j,1)                       */
        movq    %rbx, %rcx
        shrq    $2, %rcx                /* full 4-wide blocks               */
        je      .Ltail

        .p2align 4
.Lvec:
        /* centre and the six neighbours, 4 consecutive k values          */
        vmovupd (%rsi),           %ymm0  /* (i  ,j  ,k+..)  centre         */
        vaddpd  %ymm0, %ymm0, %ymm9      /* 2*centre (exact)               */
        vmovupd (%rsi,%r12,8),    %ymm1  /* (i+1,j  ,k )                    */
        vmovupd (%rsi,%r13,8),    %ymm2  /* (i-1,j  ,k )                    */
        vmovupd (%rsi,%r14,8),    %ymm3  /* (i  ,j+1,k )                    */
        vmovupd (%rsi,%r15,8),    %ymm4  /* (i  ,j-1,k )                    */
        vmovupd 8(%rsi),          %ymm5  /* (i  ,j  ,k+1)                   */
        vmovupd -8(%rsi),         %ymm6  /* (i  ,j  ,k-1)                   */

        /* 0.125*(c(i+1) - 2c + c(i-1))                                    */
        vsubpd  %ymm9, %ymm1, %ymm7
        vaddpd  %ymm2, %ymm7, %ymm7
        vmulpd  %ymm14, %ymm7, %ymm7

        /* + 0.125*(c(j+1) - 2c + c(j-1))                                  */
        vsubpd  %ymm9, %ymm3, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm14, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7

        /* + 0.125*(c(k+1) - 2c + c(k-1))                                  */
        vsubpd  %ymm9, %ymm5, %ymm8
        vaddpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm14, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7

        /* + centre                                                        */
        vaddpd  %ymm0, %ymm7, %ymm7
        vmovupd %ymm7, (%rdi)

        addq    $32, %rsi
        addq    $32, %rdi
        decq    %rcx
        jg      .Lvec

.Ltail:                                 /* 0..3 remaining elements         */
        movq    %rbx, %rcx
        andq    $3, %rcx
        je      .Lkj

        .p2align 4
.Lscalar:                               /* exactly the same op order       */
        vmovsd  (%rsi),           %xmm0
        vaddsd  %xmm0, %xmm0, %xmm9
        vmovsd  (%rsi,%r12,8),    %xmm1
        vmovsd  (%rsi,%r13,8),    %xmm2
        vmovsd  (%rsi,%r14,8),    %xmm3
        vmovsd  (%rsi,%r15,8),    %xmm4
        vmovsd  8(%rsi),          %xmm5
        vmovsd  -8(%rsi),         %xmm6

        vsubsd  %xmm9, %xmm1, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vmulsd  %xmm14, %xmm7, %xmm7

        vsubsd  %xmm9, %xmm3, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7

        vsubsd  %xmm9, %xmm5, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7

        vaddsd  %xmm0, %xmm7, %xmm7
        vmovsd  %xmm7, (%rdi)

        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jg      .Lscalar

.Lkj:                                  /* next j                          */
        leaq    (%rax,%r14,8), %rax
        leaq    (%rdx,%r14,8), %rdx
        decq    8(%rsp)
        jg      .Lj

        leaq    (%r10,%r12,8), %r10    /* next i                          */
        leaq    (%r11,%r12,8), %r11
        decq    (%rsp)
        jg      .Li

        xchgq   %r8, %r9               /* source <-> destination          */
        decq    %rbp
        jg      .Lsweep

        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .balign 32
.LCminus2:      .double -2.0
.LCeighth:      .double 0.125

        .section .note.GNU-stack,"",@progbits
