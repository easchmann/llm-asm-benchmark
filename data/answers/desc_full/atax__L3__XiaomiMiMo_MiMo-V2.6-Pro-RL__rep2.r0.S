/*
 *  void atax(long m, long n, const double *A, const double *x,
 *            double *y, double *tmp);
 *
 *      tmp = A * x          (m entries)
 *      y   = A^T * tmp      (n entries)
 *
 *  A is an m x n row-major matrix (A[i][j] == A[i*n + j]); x, y have n
 *  entries; tmp has m entries.  No array overlaps another, m, n >= 1,
 *  and y is output only (its incoming contents may be clobbered).
 *
 *  System V AMD64 ABI:  m=%rdi  n=%rsi  A=%rdx  x=%rcx  y=%r8  tmp=%r9
 *
 *  Pass 1 walks the rows of A sequentially and computes one dot product
 *  per row into tmp[i], accumulating with four independent AVX vectors
 *  (16 elements per iteration) with 8/4-wide and scalar tails.
 *
 *  Pass 2 zeroes y and then does an axpy per row (y += tmp[i] * A[i][*]).
 *  The columns are visited in blocks of 128 so that the block of y is
 *  reused from L1 for every row instead of being re-read/re-written from
 *  cache/memory, which would otherwise cost O(m*n) extra traffic.
 *
 *  Only SSE2/AVX/AVX2 instructions are used; no calls are made.
 */

        .text
        .globl  atax
        .type   atax, @function
        .align  16
atax:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* m                    */
        movq    %rsi, %r13              /* n                    */
        movq    %rdx, %r14              /* A                    */
        movq    %rcx, %r15              /* x                    */
        /* %r8 = y (output), %r9 = tmp (scratch)                */

        /* =================== pass 1: tmp = A * x =================== */

        movq    %r14, %rdx              /* walk over rows of A  */
        movq    %r9,  %r10              /* walk over tmp        */
        movq    %r12, %rdi              /* rows left            */
.Lp1_row:
        testq   %rdi, %rdi
        jz      .Lpass2

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator */

        movq    %r15, %rcx              /* x walk pointer       */
        movq    %r13, %rax              /* columns left         */

        cmpq    $16, %rax
        jb      .Lp1_left
.Lp1_vec16:                             /* 16 columns per iteration  */
        vmovupd (%rdx), %ymm2
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rdx), %ymm2
        vmovupd 32(%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        vmovupd 64(%rdx), %ymm2
        vmovupd 64(%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        vmovupd 96(%rdx), %ymm2
        vmovupd 96(%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        addq    $128, %rdx
        addq    $128, %rcx
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lp1_vec16

.Lp1_left:
        cmpq    $8, %rax
        jb      .Lp1_4
        vmovupd (%rdx), %ymm2
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rdx), %ymm2
        vmovupd 32(%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %rax

.Lp1_4:
        cmpq    $4, %rax
        jb      .Lp1_scal
        vmovupd (%rdx), %ymm2
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rax

.Lp1_scal:                              /* 0..3 remaining elements */
        testq   %rax, %rax
        jz      .Lp1_sum
.Lp1_scal_loop:
        vmovsd  (%rdx), %xmm2
        vmulsd  (%rcx), %xmm2, %xmm2
        vaddsd  %xmm8, %xmm2, %xmm8
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rax
        jnz     .Lp1_scal_loop

.Lp1_sum:                               /* horizontal sum -> tmp[i] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm2     /* [a0+a2 , a1+a3]         */
        vunpckhpd %xmm2, %xmm2, %xmm1   /* [a1+a3 , ...]           */
        vaddsd  %xmm1, %xmm2, %xmm2     /* a0+a1+a2+a3             */
        vaddsd  %xmm8, %xmm2, %xmm2     /* + scalar tail           */
        vmovsd  %xmm2, (%r10)

        addq    $8, %r10                /* tmp[i] is done, row ptr */
        decq    %rdi                    /* already points to row+1 */
        jmp     .Lp1_row

        /* ============== pass 2: y = A^T * tmp (blocked) ============== */

.Lpass2:
        /* y is output only: clear it first                         */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8, %rdx
        movq    %r13, %rax
        cmpq    $4, %rax
        jb      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_loop:
        movq    $0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lzero_loop
.Lzero_done:

        xorq    %r11, %r11              /* j0: first column of block */
.Lp2_chunk:
        movq    %r13, %r10
        subq    %r11, %r10              /* columns still to do      */
        cmpq    $128, %r10
        jbe     .Lp2_len_ok
        movq    $128, %r10              /* block length L           */
.Lp2_len_ok:
        leaq    (%r14,%r11,8), %rdx     /* A pointer of row 0 block */
        movq    %r9,  %rsi              /* tmp pointer              */
        movq    %r12, %rdi              /* rows left                */

.Lp2_row:
        testq   %rdi, %rdi
        jz      .Lp2_chunk_done

        vbroadcastsd (%rsi), %ymm3      /* s = tmp[i]               */
        leaq    (%r8,%r11,8), %rcx      /* y pointer for the block  */

        movq    %r10, %rax
        cmpq    $16, %rax
        jb      .Lp2_left
.Lp2_vec16:                             /* y += s * A row block     */
        vmovupd (%rdx), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        vmovupd 32(%rdx), %ymm1
        vmovupd 32(%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx)

        vmovupd 64(%rdx), %ymm1
        vmovupd 64(%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 64(%rcx)

        vmovupd 96(%rdx), %ymm1
        vmovupd 96(%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 96(%rcx)

        addq    $128, %rdx
        addq    $128, %rcx
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lp2_vec16

.Lp2_left:
        cmpq    $8, %rax
        jb      .Lp2_4
        vmovupd (%rdx), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        vmovupd 32(%rdx), %ymm1
        vmovupd 32(%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx)

        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %rax

.Lp2_4:
        cmpq    $4, %rax
        jb      .Lp2_scal
        vmovupd (%rdx), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rax

.Lp2_scal:                              /* 0..3 remaining elements  */
        testq   %rax, %rax
        jz      .Lp2_row_next
.Lp2_scal_loop:
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%rcx), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx)
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rax
        jnz     .Lp2_scal_loop

.Lp2_row_next:
        /* %rax == 0 here: move %rdx from the end of the block in row i */
        /* to the start of the very same block in row i+1.              */
        subq    %r10, %rax              /* rax = -L                 */
        leaq    (%rdx,%r13,8), %rdx     /* + n*8 : next row         */
        leaq    (%rdx,%rax,8), %rdx     /* - L*8 : back to j0       */
        addq    $8, %rsi                /* tmp[i+1]                 */
        decq    %rdi
        jmp     .Lp2_row

.Lp2_chunk_done:
        addq    %r10, %r11              /* j0 += L                  */
        cmpq    %r13, %r11
        jb      .Lp2_chunk

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   atax, .-atax
