/*
 * mm2
 *
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D);
 *
 *   A   : ni x nk      (row major)
 *   B   : nk x nj      (row major)
 *   C   : nj x nl      (row major)
 *   D   : ni x nl      (row major, input and output)
 *   tmp : ni x nj      (row major, scratch)
 *
 *   tmp = alpha * (A * B)
 *   D   = beta  * D + tmp * C
 *
 * System V AMD64 ABI argument registers used here:
 *      rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *      xmm0 = alpha, xmm1 = beta
 *      r8 = tmp, r9 = A
 *      [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (at function entry)
 *
 * Only AVX / SSE2 instructions are used (no FMA, no AVX-512).
 *
 * Plan:
 *   Phase 1 (tmp = alpha*A*B)
 *     for every row i of A / tmp:
 *       for every block of 4 columns j of tmp:
 *         acc = 0
 *         for k = 0..nk-1:  acc += A[i,k] * B[k,j..j+3]   (four at a time)
 *         tmp[i,j..j+3] = alpha * acc
 *       the (0..3) left over columns are done with scalar code
 *
 *   Phase 2 (D = beta*D + tmp*C)
 *     for every row i of tmp / D:
 *       for every block of 4 columns l of D:
 *         acc = beta * D[i,l..l+3]
 *         for j = 0..nj-1:  acc += tmp[i,j] * C[j,l..l+3]
 *         D[i,l..l+3] = acc
 *       the (0..3) left over columns are done with scalar code
 *
 *   The loop nest keeps the inner element access contiguous in memory and
 *   works with 256-bit (four doubles) vectors.  All array accesses use
 *   unaligned moves, so no alignment assumptions are made.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* snapshot the FP parameters (ymm0/ymm1 are used as scratch later) */
        vmovapd %xmm0, %xmm6              /* alpha */
        vmovapd %xmm1, %xmm7              /* beta  */

        /* integer parameters */
        movq    %rdi, %r15                /* ni   */
        movq    %rsi, %r12                /* nj   */
        movq    %rdx, %r13                /* nk   */
        movq    %rcx, %r14                /* nl   */
        movq    %r8,  %rbx                /* tmp  */
        movq    %r9,  %rbp                /* A    */

        /*--------------------------------------------------------------
         * Phase 1:  tmp = alpha * (A * B)
         *   A : ni x nk, B : nk x nj, tmp : ni x nj
         *--------------------------------------------------------------*/
        vmovddup    %xmm6, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3   /* ymm3 = alpha repeated 4x */

        movq    %r12, %r10                /* r10 = nj & ~3 (vector part) */
        andq    $-4,  %r10

        movq    56(%rsp), %r9             /* B                          */
        movq    %rbx, %r8                 /* current tmp row pointer    */
        movq    %rbp, %rsi                /* current A   row pointer    */
        movq    %r15, %rdi                /* remaining rows of A        */

.Lrow1:
        xorq    %rdx, %rdx                /* j column index             */
        jmp     .Lchk1

        /* -- blocks of 4 columns of tmp -- */
.Lcs1:
        vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator                */
        xorq    %rcx, %rcx                /* k = 0                      */
        movq    %rdx, %rax                /* index into B: k*nj + j     */
.Lk1:
        vbroadcastsd (%rsi,%rcx,8), %ymm2 /* A[i,k]                     */
        vmovupd     (%r9,%rax,8),  %ymm1  /* B[k, j..j+3]               */
        vmulpd      %ymm2, %ymm1,  %ymm1
        vaddpd      %ymm1, %ymm0,  %ymm0
        addq        %r12, %rax            /* B index += nj              */
        incq        %rcx                  /* k++                        */
        cmpq        %r13, %rcx            /* k < nk ?                   */
        jb          .Lk1
        vmulpd      %ymm3, %ymm0, %ymm0   /* * alpha                    */
        vmovupd     %ymm0, (%r8,%rdx,8)   /* tmp[i, j..j+3]             */
        addq        $4, %rdx
.Lchk1:
        cmpq    %r10, %rdx                /* more full 4-blocks?        */
        jb      .Lcs1

        /* -- at most 3 remaining columns of tmp -- */
        cmpq    %r12, %rdx
        jae     .Lnext1
.Lsc1:
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rcx, %rcx
        movq    %rdx, %rax
.Lks1:
        vmovsd  (%rsi,%rcx,8), %xmm2      /* A[i,k]                     */
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2/* * B[k, j]                  */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r12, %rax                /* B index += nj              */
        incq    %rcx
        cmpq    %r13, %rcx
        jb      .Lks1
        vmulsd  %xmm6, %xmm0, %xmm0       /* * alpha                    */
        vmovsd  %xmm0, (%r8,%rdx,8)       /* tmp[i, j]                  */
        incq    %rdx
        cmpq    %r12, %rdx
        jb      .Lsc1

.Lnext1:
        leaq    (%r8,%r12,8), %r8         /* next row of tmp            */
        leaq    (%rsi,%r13,8), %rsi       /* next row of A              */
        decq    %rdi
        jnz     .Lrow1

        /*--------------------------------------------------------------
         * Phase 2:  D = beta * D + tmp * C
         *   tmp : ni x nj, C : nj x nl, D : ni x nl
         *--------------------------------------------------------------*/
        vmovddup    %xmm7, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4   /* ymm4 = beta repeated 4x */

        movq    %r14, %r10                /* r10 = nl & ~3 (vector part) */
        andq    $-4,  %r10

        movq    64(%rsp), %r9             /* C                           */
        movq    72(%rsp), %rsi            /* current D   row pointer     */
        movq    %rbx, %r8                 /* current tmp row pointer     */
        movq    %r15, %rdi                /* remaining rows of D         */

.Lrow2:
        xorq    %rdx, %rdx                /* l column index              */
        jmp     .Lchk2

        /* -- blocks of 4 columns of D -- */
.Lcs2:
        vmovupd (%rsi,%rdx,8), %ymm0      /* D[i, l..l+3]                */
        vmulpd  %ymm4, %ymm0, %ymm0       /* * beta                      */
        xorq    %rcx, %rcx                /* j = 0                       */
        movq    %rdx, %rax                /* index into C: j*nl + l      */
.Lj2:
        vbroadcastsd (%r8,%rcx,8), %ymm2  /* tmp[i,j]                    */
        vmovupd     (%r9,%rax,8),  %ymm1  /* C[j, l..l+3]                */
        vmulpd      %ymm2, %ymm1,  %ymm1
        vaddpd      %ymm1, %ymm0,  %ymm0
        addq        %r14, %rax            /* C index += nl               */
        incq        %rcx                  /* j++                         */
        cmpq        %r12, %rcx            /* j < nj ?                    */
        jb          .Lj2
        vmovupd     %ymm0, (%rsi,%rdx,8)  /* D[i, l..l+3]                */
        addq        $4, %rdx
.Lchk2:
        cmpq    %r10, %rdx                /* more full 4-blocks?         */
        jb      .Lcs2

        /* -- at most 3 remaining columns of D -- */
        cmpq    %r14, %rdx
        jae     .Lnext2
.Lsc2:
        vmovsd  (%rsi,%rdx,8), %xmm0      /* D[i, l]                     */
        vmulsd  %xmm7, %xmm0, %xmm0       /* * beta                      */
        xorq    %rcx, %rcx
        movq    %rdx, %rax
.Ljs2:
        vmovsd  (%r8,%rcx,8), %xmm2       /* tmp[i,j]                    */
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2/* * C[j, l]                   */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r14, %rax                /* C index += nl               */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Ljs2
        vmovsd  %xmm0, (%rsi,%rdx,8)      /* D[i, l]                     */
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Lsc2

.Lnext2:
        leaq    (%rsi,%r14,8), %rsi       /* next row of D               */
        leaq    (%r8,%r12,8), %r8         /* next row of tmp             */
        decq    %rdi
        jnz     .Lrow2

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
