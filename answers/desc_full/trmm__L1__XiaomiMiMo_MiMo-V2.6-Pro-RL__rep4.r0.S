/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   SysV ABI:  rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B
 *
 *   A is m x m, row-major, unit lower triangular (only A[k][i], k > i, is used).
 *   B is m x n, row-major, in/out.
 *
 *   for i = 0 .. m-1 (increasing):
 *       for j = 0 .. n-1:
 *           B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 *   Rows of B are touched in increasing i order, so when row i is computed all
 *   rows k > i are still the original ones, exactly as the specification's
 *   row order requires.  Row i is written last within its own iteration, and the
 *   columns of a row are independent of each other.
 *
 *   Inner loops use AVX (256-bit, 4 columns at a time) with two independent
 *   accumulators; remaining columns are handled scalar.  No calls are made.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        leaq    (,%rsi,8), %r12         /* r12 = 8*n : row stride of B          */
        leaq    (,%rdi,8), %r13         /* r13 = 8*m : row stride of A          */
        movq    %rdi, %r14              /* r14 = m                              */
        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha (all 4 lanes)           */

        movq    %rcx, %rbx              /* rbx = &B[i][0]  (row pointer)        */
        movq    %rdx, %rbp              /* rbp = &A[i][i]  (diagonal pointer)   */
        xorl    %edi, %edi              /* i = 0                                */

        .p2align 4
.Lrow:
        leaq    -1(%r14), %r11          /* r11 = m - i - 1 : rows to accumulate */
        subq    %rdi, %r11

        leaq    (%rbx,%r12), %rax       /* rax = end of row i                   */
        movq    %rbx, %r8               /* r8  = &B[i][j]                       */

        .p2align 4
.Lvec_check:
        leaq    32(%r8), %r10
        cmpq    %rax, %r10
        ja      .Ltail                  /* fewer than 4 columns left            */

        /* ---- 4 columns at a time ------------------------------------- */
        vmovupd (%r8), %ymm0            /* acc  = B[i][j..j+3]                  */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc1 = 0                             */
        leaq    (%rbp,%r13), %rsi       /* rsi = &A[i+1][i]                     */
        leaq    (%r8,%r12), %rdx        /* rdx = &B[i+1][j]                     */
        movq    %r11, %r10

        testq   $1, %r10                /* odd number of rows: peel one         */
        je      .Lvec_peel_done
        vbroadcastsd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r13, %rsi
        addq    %r12, %rdx
        decq    %r10

.Lvec_peel_done:
        testq   %r10, %r10
        je      .Lvec_done
        shrq    $1, %r10                /* two rows per iteration               */

        .p2align 4
.Lvec_pair:
        vbroadcastsd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r13, %rsi
        addq    %r12, %rdx

        vbroadcastsd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    %r13, %rsi
        addq    %r12, %rdx

        decq    %r10
        jnz     .Lvec_pair

.Lvec_done:
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0   /* acc *= alpha                         */
        vmovupd %ymm0, (%r8)            /* B[i][j..j+3] = result                */
        addq    $32, %r8
        jmp     .Lvec_check

        /* ---- tail: one column at a time ------------------------------ */
        .p2align 4
.Ltail:
        cmpq    %rax, %r8
        jae     .Lnext_row

        vmovsd  (%r8), %xmm0            /* acc = B[i][j]                        */
        leaq    (%rbp,%r13), %rsi       /* rsi = &A[i+1][i]                     */
        leaq    (%r8,%r12), %rdx        /* rdx = &B[i+1][j]                     */
        movq    %r11, %r10
        testq   %r10, %r10
        je      .Ltail_scale

        .p2align 4
.Ltail_k:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r13, %rsi
        addq    %r12, %rdx
        decq    %r10
        jnz     .Ltail_k

.Ltail_scale:
        vmulsd  %xmm15, %xmm0, %xmm0   /* acc *= alpha                         */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        jmp     .Ltail

        /* ---- next row of B ------------------------------------------- */
.Lnext_row:
        addq    %r12, %rbx              /* B row pointer                        */
        addq    %r13, %rbp
        addq    $8, %rbp                /* A diagonal element A[i+1][i+1]       */
        incq    %rdi
        cmpq    %r14, %rdi
        jb      .Lrow

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
