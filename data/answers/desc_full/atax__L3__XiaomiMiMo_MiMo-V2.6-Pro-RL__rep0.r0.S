/* ---------------------------------------------------------------------------
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 *   A   : m x n matrix, row-major  (element (i,j) = A[i*n + j])
 *   x   : n elements
 *   y   : n elements   -> output:  y = A' * (A * x)
 *   tmp : m elements   -> scratch: tmp = A * x
 *
 * Implementation:
 *   Pass 1: tmp[i] = dot(A[i,:], x)              (contiguous vector dot)
 *   Pass 2: y += tmp[i] * A[i,:]  for every i    (rank-1 update over rows,
 *           streaming, contiguous memory access, AVX2, 8/4/1 wide)
 *
 * System V AMD64 ABI:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * ------------------------------------------------------------------------ */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* m  */
        movq    %rsi, %r13              /* n  */
        movq    %rdx, %r14              /* A  */
        movq    %rcx, %r15              /* x  */
        /* %r8 = y and %r9 = tmp are kept as bases for the whole routine */

/* =========================================================================
 * Pass 1:  tmp[i] = sum_j A[i*n + j] * x[j]      ,  i = 0 .. m-1
 * ========================================================================= */
        movq    %r14, %rdx              /* walk over rows of A         */
        movq    %r9,  %rcx              /* walk over tmp               */
        movq    %r12, %rdi              /* rows left                   */

.Lrow_dot:
        movq    %rdx, %r10              /* current row of A            */
        movq    %r15, %r11              /* x                           */
        movq    %r13, %rax              /* elements left in the row    */
        vxorpd  %ymm0, %ymm0, %ymm0    /* accumulators                */
        vxorpd  %ymm3, %ymm3, %ymm3

        cmpq    $8, %rax
        jb      .Ldot4
.Ldot8:                                 /* 8 doubles per iteration     */
        vmovupd (%r10),      %ymm1
        vmulpd  (%r11),      %ymm1, %ymm1
        vmovupd 32(%r10),    %ymm2
        vmulpd  32(%r11),    %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $64, %r10
        addq    $64, %r11
        subq    $8,  %rax
        cmpq    $8,  %rax
        jae     .Ldot8
        vaddpd  %ymm3, %ymm0, %ymm0

.Ldot4:
        cmpq    $4, %rax
        jb      .Ldot_red
.Ldot4_loop:                            /* 4 doubles per iteration     */
        vmovupd (%r10),   %ymm1
        vmulpd  (%r11),   %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4,  %rax
        cmpq    $4,  %rax
        jae     .Ldot4_loop

.Ldot_red:                              /* horizontal sum of ymm0      */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = vector sum        */

        testq   %rax, %rax
        jz      .Ldot_store
.Ldot_scalar:                           /* remaining elements          */
        vmovsd  (%r10), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ldot_scalar

.Ldot_store:
        vmovsd  %xmm0, (%rcx)           /* tmp[i] = ...                */
        addq    $8, %rcx
        leaq    (%rdx,%r13,8), %rdx     /* next row: A += n            */
        decq    %rdi
        jnz     .Lrow_dot

/* =========================================================================
 * Zero y (output only, its initial contents are undefined)
 * ========================================================================= */
        movq    %r8,  %rdi
        movq    %r13, %rax
        vxorpd  %ymm0, %ymm0, %ymm0

        cmpq    $8, %rax
        jb      .Lzero4
.Lzero8:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lzero8
.Lzero4:
        cmpq    $4, %rax
        jb      .Lzero_scalar
.Lzero4_loop:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero4_loop
.Lzero_scalar:
        testq   %rax, %rax
        jz      .Lupd_start
.Lzero_scalar_loop:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_scalar_loop

/* =========================================================================
 * Pass 2:  y += tmp[i] * A[i,:]      ,  i = 0 .. m-1
 *          (i.e. y = A' * tmp)
 * ========================================================================= */
.Lupd_start:
        movq    %r14, %rdx              /* walk over rows of A         */
        movq    %r9,  %rcx              /* walk over tmp               */
        movq    %r12, %rdi              /* rows left                   */

.Lupd_row:
        vbroadcastsd (%rcx), %ymm4      /* s = tmp[i]                  */
        movq    %r8,  %r10              /* y                           */
        movq    %rdx, %r11              /* current row of A            */
        movq    %r13, %rax              /* n                           */

        cmpq    $8, %rax
        jb      .Lupd4
.Lupd8:                                 /* 8 doubles per iteration     */
        vmovupd (%r10),   %ymm0
        vmovupd 32(%r10), %ymm1
        vmovupd (%r11),   %ymm2
        vmovupd 32(%r11), %ymm3
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lupd8

.Lupd4:
        cmpq    $4, %rax
        jb      .Lupd_scalar
.Lupd4_loop:                            /* 4 doubles per iteration     */
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lupd4_loop

.Lupd_scalar:                           /* remaining elements          */
        testq   %rax, %rax
        jz      .Lupd_next
.Lupd_scalar_loop:
        vmovsd  (%r10), %xmm0
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lupd_scalar_loop

.Lupd_next:
        addq    $8, %rcx                /* next tmp element            */
        leaq    (%rdx,%r13,8), %rdx     /* next row of A               */
        decq    %rdi
        jnz     .Lupd_row

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
