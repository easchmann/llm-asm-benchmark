/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n x n x n double arrays, element (i,j,k) is at
 * ((i*n) + j)*n + k, i.e. k is the contiguous dimension.
 *
 * One time step consists of two sweeps over the interior points
 * 1 <= i,j,k <= n-2 :
 *
 *   B = A + 0.125*( D_i A + D_j A + D_k A )
 *   A = B + 0.125*( D_i B + D_j B + D_k B )
 *
 * with   D_x src = src[..x+1..] - 2*src[..x..] + src[..x-1..] ,
 * evaluated as
 *      d_i = (src[i+1][j][k] - 2*c) + src[i-1][j][k]
 *      d_j = (src[i][j+1][k] - 2*c) + src[i][j-1][k]
 *      d_k = (src[i][j][k+1] - 2*c) + src[i][j][k-1]
 *      dst = c + 0.125*( (d_i + d_j) + d_k )       with c = src[i][j][k].
 *
 * Boundary elements of both arrays are never written.
 *
 * The contiguous k dimension is vectorised with AVX: 4 doubles per ymm,
 * main loop unrolled 2 x (8 columns per iteration) with a 4-wide and a
 * scalar tail.  Because the k range is 1..n-2, the k+1 access of a vector
 * chunk reaches at most column n-1 and the k-1 access at least column 0,
 * so all loads stay inside the row / array.
 *
 * Only VEX (AVX / SSE2-style) instructions are used; no calls, no AVX-512.
 */

        .text

        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* stack slot: i-loop counter       */

        movq    %rdi, %r14              /* r14 = tsteps                     */
        movq    %rsi, %r15              /* r15 = n                          */
        movq    %rdx, %r13              /* r13 = source base                */
        movq    %rcx, %r12              /* r12 = destination base           */

        leaq    (,%r15,8), %r10         /* r10 = row  stride  = 8n          */
        movq    %r15, %r11
        imulq   %r10, %r11              /* r11 = plane stride = 8n*n = 8n^2 */

        testq   %r14, %r14
        jle     .Ldone
        addq    %r14, %r14              /* 2 sweeps per time step           */

        vmovupd .Lc0125(%rip), %ymm15   /* 4 x 0.125                        */

        .p2align 4
.Lsweeps:
        /*
         * Row pointers at element (1,1,1) of the current source / dest:
         *   rdx = &src[i  ][j  ][k]          rax = &src[i+1][j  ][k]
         *   rcx = &src[i-1][j  ][k]          rsi = &src[i  ][j+1][k]
         *   rdi = &src[i  ][j-1][k]          rbx = &dst[i  ][j  ][k]
         * r8  = byte offset inside the current row (0 at each row start).
         */
        leaq    (%r13,%r11), %rdx       /* plane i = 1                      */
        leaq    8(%rdx,%r10), %rdx      /* rdx = &(1,1,1)                   */
        leaq    (%rdx,%r11), %rax       /* rax = &(2,1,1)                   */
        leaq    (%rdx,%r10), %rsi       /* rsi = &(1,2,1)                   */
        movq    %rdx, %rcx
        subq    %r11, %rcx              /* rcx = &(0,1,1)                   */
        movq    %rdx, %rdi
        subq    %r10, %rdi              /* rdi = &(1,0,1)                   */
        movq    %r12, %rbx
        addq    %r11, %rbx
        addq    %r10, %rbx
        addq    $8, %rbx                /* rbx = dst &(1,1,1)               */

        leaq    -2(%r15), %rbp
        movq    %rbp, (%rsp)            /* i counter = n-2                  */

        .p2align 4
.Liloop:
        leaq    -2(%r15), %r9           /* j counter = n-2                  */

        .p2align 4
.Ljloop:
        leaq    -2(%r15), %rbp          /* k counter = n-2                  */
        xorl    %r8d, %r8d              /* byte offset within the row       */
        cmpq    $8, %rbp
        jb      .Lk4

        .p2align 4
.Lk8:
        /* ==== columns k .. k+3 : byte offset r8 ==== */
        vmovupd    (%rdx,%r8),  %ymm0   /* c                              */
        vmovupd    8(%rdx,%r8), %ymm1   /* c at k+1 .. k+4                */
        vmovupd   -8(%rdx,%r8), %ymm2   /* c at k-1 .. k+2                */
        vmovupd    (%rax,%r8),  %ymm3   /* i+1                            */
        vmovupd    (%rcx,%r8),  %ymm4   /* i-1                            */
        vmovupd    (%rsi,%r8),  %ymm5   /* j+1                            */
        vmovupd    (%rdi,%r8),  %ymm6   /* j-1                            */
        vaddpd     %ymm0, %ymm0, %ymm7  /* 2*c                            */
        vsubpd     %ymm7, %ymm3, %ymm3  /* i+1 - 2c                       */
        vaddpd     %ymm4, %ymm3, %ymm3  /* d_i                            */
        vsubpd     %ymm7, %ymm5, %ymm5
        vaddpd     %ymm6, %ymm5, %ymm5  /* d_j                            */
        vsubpd     %ymm7, %ymm1, %ymm1
        vaddpd     %ymm2, %ymm1, %ymm1  /* d_k                            */
        vaddpd     %ymm5, %ymm3, %ymm3  /* d_i + d_j                      */
        vaddpd     %ymm1, %ymm3, %ymm3  /* (d_i + d_j) + d_k              */
        vmulpd     %ymm15, %ymm3, %ymm3 /* * 0.125                        */
        vaddpd     %ymm3, %ymm0, %ymm0
        vmovupd    %ymm0,   (%rbx,%r8)

        /* ==== columns k+4 .. k+7 : byte offset r8+32 ==== */
        vmovupd   32(%rdx,%r8),  %ymm0
        vmovupd   40(%rdx,%r8),  %ymm1   /* k+5 .. k+8                     */
        vmovupd   24(%rdx,%r8),  %ymm2   /* k+3 .. k+6                     */
        vmovupd   32(%rax,%r8),  %ymm3
        vmovupd   32(%rcx,%r8),  %ymm4
        vmovupd   32(%rsi,%r8),  %ymm5
        vmovupd   32(%rdi,%r8),  %ymm6
        vaddpd     %ymm0, %ymm0, %ymm7
        vsubpd     %ymm7, %ymm3, %ymm3
        vaddpd     %ymm4, %ymm3, %ymm3
        vsubpd     %ymm7, %ymm5, %ymm5
        vaddpd     %ymm6, %ymm5, %ymm5
        vsubpd     %ymm7, %ymm1, %ymm1
        vaddpd     %ymm2, %ymm1, %ymm1
        vaddpd     %ymm5, %ymm3, %ymm3
        vaddpd     %ymm1, %ymm3, %ymm3
        vmulpd     %ymm15, %ymm3, %ymm3
        vaddpd     %ymm3, %ymm0, %ymm0
        vmovupd    %ymm0, 32(%rbx,%r8)

        addq    $64, %r8
        subq    $8, %rbp
        cmpq    $8, %rbp
        jae     .Lk8

.Lk4:
        cmpq    $4, %rbp
        jb      .Lksc

        /* ==== 4 columns left ==== */
        vmovupd    (%rdx,%r8),  %ymm0
        vmovupd    8(%rdx,%r8), %ymm1
        vmovupd   -8(%rdx,%r8), %ymm2
        vmovupd    (%rax,%r8),  %ymm3
        vmovupd    (%rcx,%r8),  %ymm4
        vmovupd    (%rsi,%r8),  %ymm5
        vmovupd    (%rdi,%r8),  %ymm6
        vaddpd     %ymm0, %ymm0, %ymm7
        vsubpd     %ymm7, %ymm3, %ymm3
        vaddpd     %ymm4, %ymm3, %ymm3
        vsubpd     %ymm7, %ymm5, %ymm5
        vaddpd     %ymm6, %ymm5, %ymm5
        vsubpd     %ymm7, %ymm1, %ymm1
        vaddpd     %ymm2, %ymm1, %ymm1
        vaddpd     %ymm5, %ymm3, %ymm3
        vaddpd     %ymm1, %ymm3, %ymm3
        vmulpd     %ymm15, %ymm3, %ymm3
        vaddpd     %ymm3, %ymm0, %ymm0
        vmovupd    %ymm0,   (%rbx,%r8)

        addq    $32, %r8
        subq    $4, %rbp

.Lksc:
        testq   %rbp, %rbp
        jz      .Ljnext

        .p2align 4
.Lkscloop:
        /* ==== scalar tail ==== */
        vmovsd    (%rdx,%r8),   %xmm0   /* c                              */
        vmovsd    8(%rdx,%r8),  %xmm1   /* c at k+1                       */
        vmovsd   -8(%rdx,%r8),  %xmm2   /* c at k-1                       */
        vmovsd    (%rax,%r8),   %xmm3
        vmovsd    (%rcx,%r8),   %xmm4
        vmovsd    (%rsi,%r8),   %xmm5
        vmovsd    (%rdi,%r8),   %xmm6
        vaddsd    %xmm0, %xmm0, %xmm7
        vsubsd    %xmm7, %xmm3, %xmm3
        vaddsd    %xmm4, %xmm3, %xmm3   /* d_i                            */
        vsubsd    %xmm7, %xmm5, %xmm5
        vaddsd    %xmm6, %xmm5, %xmm5   /* d_j                            */
        vsubsd    %xmm7, %xmm1, %xmm1
        vaddsd    %xmm2, %xmm1, %xmm1   /* d_k                            */
        vaddsd    %xmm5, %xmm3, %xmm3
        vaddsd    %xmm1, %xmm3, %xmm3
        vmulsd    .Lc0125(%rip), %xmm3, %xmm3
        vaddsd    %xmm3, %xmm0, %xmm0
        vmovsd    %xmm0,   (%rbx,%r8)

        addq    $8, %r8
        decq    %rbp
        jnz     .Lkscloop

.Ljnext:
        /* next j row: every pointer advances by one row */
        addq    %r10, %rax
        addq    %r10, %rcx
        addq    %r10, %rdx
        addq    %r10, %rsi
        addq    %r10, %rdi
        addq    %r10, %rbx
        decq    %r9
        jnz     .Ljloop

        /*
         * After the j loop all pointers sit on row j = n-1 (k = 1).
         * For the next plane they must move to row j = 1 of plane i+1:
         *   delta = 8n^2 - (n-2)*8n = 16n = 2 * row_stride.
         */
        leaq    (%rax,%r10,2), %rax
        leaq    (%rcx,%r10,2), %rcx
        leaq    (%rdx,%r10,2), %rdx
        leaq    (%rsi,%r10,2), %rsi
        leaq    (%rdi,%r10,2), %rdi
        leaq    (%rbx,%r10,2), %rbx
        decq    (%rsp)
        jnz     .Liloop

        /* second half of the time step: swap source and destination */
        xchgq   %r12, %r13
        decq    %r14
        jnz     .Lsweeps

.Ldone:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.Lc0125:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125

        .section .note.GNU-stack,"",@progbits
