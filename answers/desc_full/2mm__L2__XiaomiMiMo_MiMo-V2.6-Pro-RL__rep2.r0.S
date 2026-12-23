/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   D = alpha * A * B * C + beta * D
 *
 *   A   : ni x nk      B   : nk x nj
 *   C   : nj x nl      D   : ni x nl      tmp : ni x nj
 * all row-major.  tmp is used as scratch space for A*B (its final contents
 * are not checked).  No array overlaps another.
 *
 * Implementation
 *   Phase 1 :  tmp = A * B                      (i,k,j triple loop)
 *   Phase 2 :  D  = alpha * tmp * C + beta * D   (i,l scaled then j,l)
 *
 * Inner loops use AVX 256-bit instructions (4 doubles / vector).  Every
 * inner loop is followed by a scalar tail so that arbitrary sizes work.
 * No function calls, no callee-saved register is clobbered without saving.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /*
         * Local save area (all offsets relative to %rsp):
         *   0  tmp base, 8 A base, 16 ni, 24 nj, 32 nk, 40 nl,
         *   48 alpha, 56 beta
         * Stack arguments (frame pointer addressing):
         *   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
         */
        movq    %r8, 0(%rsp)            /* tmp              */
        movq    %r9, 8(%rsp)            /* A                */
        movq    %rdi, 16(%rsp)          /* ni               */
        movq    %rsi, 24(%rsp)          /* nj               */
        movq    %rdx, 32(%rsp)          /* nk               */
        movq    %rcx, 40(%rsp)          /* nl               */
        vmovsd  %xmm0, 48(%rsp)         /* alpha            */
        vmovsd  %xmm1, 56(%rsp)         /* beta             */

        /* vector copies of the two scalars */
        vbroadcastsd 48(%rsp), %ymm8    /* ymm8 = alpha (all lanes) */
        vbroadcastsd 56(%rsp), %ymm9    /* ymm9 = beta  (all lanes) */

        /* row strides in bytes */
        movq    %rsi, %rbx
        shlq    $3, %rbx                /* rbx = nj*8  (B and tmp rows) */
        movq    %rdx, %r12
        shlq    $3, %r12                /* r12 = nk*8  (A rows)         */

        /* =================================================================
         * Phase 1 :  tmp = A * B
         * ================================================================= */
        movq    0(%rsp), %r8            /* tmp row pointer             */
        movq    8(%rsp), %r10           /* A   row pointer             */
        movq    16(%rsp), %r13          /* i counter                   */

.Li1:                                   /* for i = 0 .. ni-1           */
        testq   %r13, %r13
        jz      .Lphase2

        xorq    %r11, %r11              /* j0 : byte offset in the row */

.Lj1:
        /* a full vector block of 16 doubles (128 bytes) needs 128 bytes */
        leaq    128(%r11), %rax
        cmpq    %rbx, %rax
        ja      .Ltail1

        /* ---- compute tmp[i][j0 .. j0+15] = sum_k A[i][k]*B[k][j0 ..] ---- */
        leaq    (%r8,%r11), %r14        /* &tmp[i][j0]                 */
        movq    %r10, %r9               /* &A[i][0]                    */
        movq    32(%rsp), %rcx          /* k counter = nk              */
        movq    16(%rbp), %rdx          /* &B[0][0]                    */
        addq    %r11, %rdx              /* &B[0][j0]                   */

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulators              */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

.Lk1:
        vbroadcastsd (%r9), %ymm12      /* ymm12 = A[i][k]             */
        vmovupd (%rdx), %ymm4           /* B[k][j0 .. j0+3]            */
        vmovupd 32(%rdx), %ymm5
        vmovupd 64(%rdx), %ymm6
        vmovupd 96(%rdx), %ymm7

        vmulpd  %ymm12, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm12, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  %ymm12, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm12, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $8, %r9                 /* next k in A[i]              */
        addq    %rbx, %rdx              /* next row of B               */
        decq    %rcx
        jnz     .Lk1

        vmovupd %ymm0, (%r14)           /* store the 16 results        */
        vmovupd %ymm1, 32(%r14)
        vmovupd %ymm2, 64(%r14)
        vmovupd %ymm3, 96(%r14)

        addq    $128, %r11
        jmp     .Lj1

.Ltail1:
        /* remaining columns of row i (0 .. 15 elements) */
        movq    %rbx, %rax
        subq    %r11, %rax              /* remaining bytes             */
        jz      .Lnext_i
        shrq    $3, %rax                /* remaining doubles           */
        movq    %rax, %r15              /* column counter              */
        leaq    (%r8,%r11), %r14        /* &tmp[i][j0]                 */
        movq    16(%rbp), %rdx
        addq    %r11, %rdx              /* &B[0][j0]                   */

.Ltail_j:
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0                     */
        movq    %r10, %r9               /* &A[i][0]                    */
        movq    32(%rsp), %rcx          /* k counter                   */
        movq    %rdx, %rsi              /* &B[k][j]                    */

.Ltail_k:
        vmovsd  (%rsi), %xmm2           /* B[k][j]                     */
        vmulsd  (%r9), %xmm2, %xmm2     /* * A[i][k]                   */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r9
        addq    %rbx, %rsi
        decq    %rcx
        jnz     .Ltail_k

        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        addq    $8, %rdx
        decq    %r15
        jnz     .Ltail_j

.Lnext_i:
        addq    %rbx, %r8               /* next row of tmp             */
        addq    %r12, %r10              /* next row of A               */
        decq    %r13
        jmp     .Li1

        /* =================================================================
         * Phase 2 :  D = alpha * tmp * C + beta * D
         * ================================================================= */
.Lphase2:
        movq    0(%rsp), %r8            /* tmp base                    */
        movq    16(%rsp), %r13          /* i counter                   */
        movq    40(%rsp), %r12
        shlq    $3, %r12                /* r12 = nl*8  (C and D rows)  */
        movq    32(%rbp), %r14          /* D row pointer               */

.Li2:                                   /* for i = 0 .. ni-1           */
        testq   %r13, %r13
        jz      .Lend

        /* ---- D[i][*] *= beta ---- */
        movq    %r14, %rdx
        movq    %r12, %rax

.Lscale:
        cmpq    $32, %rax
        jb      .Lscale_tail
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm9, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx)
        addq    $32, %rdx
        subq    $32, %rax
        jmp     .Lscale

.Lscale_tail:
        testq   %rax, %rax
        jz      .Ljinit
.Lscale_t:
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm9, %xmm4, %xmm4     /* beta (low lane of ymm9)     */
        vmovsd  %xmm4, (%rdx)
        addq    $8, %rdx
        subq    $8, %rax
        jnz     .Lscale_t

.Ljinit:
        movq    24(%rbp), %r9           /* &C[0][0]                    */
        movq    %r8, %r10               /* &tmp[i][0]                  */
        movq    24(%rsp), %r15          /* j counter = nj              */

.Lj2:                                   /* for j = 0 .. nj-1           */
        testq   %r15, %r15
        jz      .Lnext_i2

        vbroadcastsd (%r10), %ymm12     /* tmp[i][j]                   */
        vmulpd  %ymm8, %ymm12, %ymm12   /* t = alpha * tmp[i][j]       */

        movq    %r14, %r11              /* &D[i][0]                    */
        movq    %r12, %rax              /* nl*8 bytes                  */

.Llo:                                   /* D[i][l] += t * C[j][l]      */
        cmpq    $32, %rax
        jb      .Lltail
        vmovupd (%r9), %ymm4            /* C[j][l .. l+3]              */
        vmulpd  %ymm12, %ymm4, %ymm4
        vmovupd (%r11), %ymm5           /* D[i][l .. l+3]              */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r11)
        addq    $32, %r9
        addq    $32, %r11
        subq    $32, %rax
        jmp     .Llo

.Lltail:
        testq   %rax, %rax
        jz      .Ljnext
.Llt:
        vmovsd  (%r9), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vmovsd  (%r11), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11)
        addq    $8, %r9
        addq    $8, %r11
        subq    $8, %rax
        jnz     .Llt

.Ljnext:
        addq    $8, %r10                /* next tmp[i][j]              */
        decq    %r15
        jmp     .Lj2

.Lnext_i2:
        addq    %rbx, %r8               /* next row of tmp             */
        addq    %r12, %r14              /* next row of D               */
        decq    %r13
        jmp     .Li2

.Lend:
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
