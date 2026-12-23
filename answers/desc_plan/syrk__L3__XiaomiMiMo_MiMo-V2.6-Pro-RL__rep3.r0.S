/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * Row-major: A is n x m, C is n x n.  Only the lower triangle of C
 * (including the diagonal) is updated:
 *
 *      C[i][j] = alpha * sum_{k=0..m-1} A[i][k]*A[j][k] + beta * C[i][j]
 *      for every 0 <= j <= i <= n-1
 *
 * Entries with j > i are never read or written.  No external calls are made.
 */

        .text
        .p2align 5
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp

        /* argument reshuffle -------------------------------------------- */
        movq    %rdi, %r15              /* r15 = n                          */
        movq    %rsi, %rbx              /* rbx = m                          */
        movq    %rdi, %r13
        movq    %rsi, %r12
        shlq    $3, %r13                /* r13 = 8*n  (row stride of C)     */
        shlq    $3, %r12                /* r12 = 8*m  (row stride of A)     */
        movq    %rcx, %r14              /* r14 = A base                     */
        movq    %rcx, %rbp              /* rbp = &A[i][0], row pointer      */
        movq    %rdx, %rdi              /* rdi = &C[i][0], row pointer      */

        /* broadcast alpha -> ymm14, beta -> ymm15 ----------------------- */
        vpermilpd   $0, %xmm0, %xmm14        /* [a,a]                      */
        vinsertf128 $1, %xmm14, %ymm14, %ymm14 /* [a,a,a,a]               */
        vpermilpd   $0, %xmm1, %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        testq   %r15, %r15
        jz      .Ldone
        xorl    %esi, %esi              /* remaining columns counter = 0    */

        /* ===== outer loop over i ====================================== */
.Louter:
        incq    %rsi                    /* rsi = i+1 columns to write       */
        movq    %rdi, %rdx              /* rdx = &C[i][j], starts at j=0    */
        movq    %r14, %r8               /* r8 = &A[j][0], starts at j=0     */

        /* ---- 4-column blocks: j+3 <= i ------------------------------ */
.Lblk:
        cmpq    $4, %rsi
        jb      .Lcol_test

        leaq    (%r8,%r12), %r9         /* &A[j+1][0]                       */
        leaq    (%r9,%r12), %r10        /* &A[j+2][0]                       */
        leaq    (%r10,%r12), %r11       /* &A[j+3][0]                       */

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 dot-product accumulators       */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %rax, %rax              /* byte offset inside the rows      */
        movq    %rbx, %rcx
        shrq    $2, %rcx                /* m>>2 full 32-byte chunks         */
        jz      .Lblk_tail

        .p2align 4
.Lblk_k:
        vmovupd (%rbp,%rax), %ymm4      /* A[i][k..k+3]                     */
        vmovupd (%r8,%rax), %ymm5       /* A[j][k..k+3]                     */
        vmovupd (%r9,%rax), %ymm6       /* A[j+1]                           */
        vmovupd (%r10,%rax), %ymm7      /* A[j+2]                           */
        vmovupd (%r11,%rax), %ymm8      /* A[j+3]                           */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    $32, %rax
        decq    %rcx
        jnz     .Lblk_k

        /* scalar tail of m&3 elements (never reads past the row ends) --- */
.Lblk_tail:
        movq    %rbx, %rcx
        andq    $3, %rcx
        jz      .Lblk_red
.Lblk_tail_loop:
        vmovsd  (%rbp,%rax), %xmm4
        vmovsd  (%r8,%rax), %xmm5
        vmovsd  (%r9,%rax), %xmm6
        vmovsd  (%r10,%rax), %xmm7
        vmovsd  (%r11,%rax), %xmm8
        vmulsd  %xmm5, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0     /* lane 0 only                      */
        vmulsd  %xmm6, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm1, %xmm1
        vmulsd  %xmm7, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm2, %xmm2
        vmulsd  %xmm8, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm3, %xmm3
        addq    $8, %rax
        decq    %rcx
        jnz     .Lblk_tail_loop

        /* reduce the four dot products (result lands in column order) --- */
.Lblk_red:
        vhaddpd %ymm1, %ymm0, %ymm4     /* [s_j|2, s_j|3, s_j1|2, s_j1|3]   */
        vhaddpd %ymm3, %ymm2, %ymm5
        vhaddpd %ymm5, %ymm4, %ymm6     /* [s_j, s_{j+1}, s_{j+2}, s_{j+3}] */

        vmulpd  %ymm14, %ymm6, %ymm6    /* alpha * sums                     */
        vmovupd (%rdx), %ymm4           /* C[i][j..j+3]  (j+3 <= i)         */
        vmulpd  %ymm15, %ymm4, %ymm4    /* beta * C                         */
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx)

        addq    $32, %rdx               /* next block of 4 columns          */
        leaq    (%r11,%r12), %r8        /* r8 += 4*(8*m)                    */
        subq    $4, %rsi
        jmp     .Lblk

        /* ---- single columns ------------------------------------------ */
.Lcol_test:
        testq   %rsi, %rsi
        jz      .Lrow_next

        .p2align 4
.Lcol:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1     /* two independent accumulation chains */
        xorq    %rax, %rax
        movq    %rbx, %rcx
        shrq    $2, %rcx
        jz      .Lcol_tail
        testb   $1, %cl                 /* odd number of chunks -> peel one  */
        jz      .Lcol_pairs
        vmovupd (%rbp,%rax), %ymm2
        vmovupd (%r8,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        decq    %rcx
        jz      .Lcol_tail
.Lcol_pairs:
        shrq    $1, %rcx                /* remaining chunks come in pairs    */
.Lcol_pairs_loop:
        vmovupd (%rbp,%rax), %ymm2
        vmovupd (%r8,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rbp,%rax), %ymm4
        vmovupd 32(%r8,%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $64, %rax
        decq    %rcx
        jnz     .Lcol_pairs_loop

.Lcol_tail:
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %rbx, %rcx
        andq    $3, %rcx
        jz      .Lcol_red
.Lcol_tail_loop:
        vmovsd  (%rbp,%rax), %xmm2
        vmovsd  (%r8,%rax), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     /* lane 0 only                       */
        addq    $8, %rax
        decq    %rcx
        jnz     .Lcol_tail_loop

        /* scalar reduction: total sum ends up in lane 0 of xmm0 -------- */
.Lcol_red:
        vextractf128 $1, %ymm0, %xmm5   /* upper half                       */
        vaddpd  %xmm5, %xmm0, %xmm0     /* [a0+a2, a1+a3]                   */
        vhaddpd %xmm0, %xmm0, %xmm0     /* lane 0 = total dot product       */

        vmulsd  %xmm14, %xmm0, %xmm0    /* alpha * sum (lane 0 of ymm14)    */
        vmovsd  (%rdx), %xmm3           /* C[i][j]                          */
        vmulsd  %xmm15, %xmm3, %xmm3    /* beta * C[i][j]                   */
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)

        addq    $8, %rdx                /* next column                      */
        addq    %r12, %r8               /* next row of A for the next j     */
        decq    %rsi
        jnz     .Lcol_test

        /* ---- next row of C ------------------------------------------ */
.Lrow_next:
        addq    %r12, %rbp              /* &A[i+1][0]                       */
        addq    %r13, %rdi              /* &C[i+1][0]                       */
        decq    %r15
        jnz     .Louter

.Ldone:
        vzeroupper
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
