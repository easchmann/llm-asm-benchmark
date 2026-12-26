/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * Row-major: A is n x m, C is n x n.  Only the lower triangle of C
 * (including the diagonal) is updated:
 *
 *      C[i][j] = alpha * sum_{k=0..m-1} A[i][k] * A[j][k] + beta * C[i][j]
 *      for 0 <= j <= i <= n-1
 *
 * Entries with j > i are never read or written.  No external calls are made.
 *
 * Notes on correctness (bugs fixed compared to the earlier attempt):
 *   - The horizontal reduction of the four accumulators is done with
 *     vextractf128 + vaddpd + vmovhlps (same-register form, so operand
 *     order is irrelevant) + vaddsd, which is unambiguous and exact.
 *   - Scalar (VEX.128) instructions zero the upper 128 bits of their
 *     destination register.  The scalar tail of the k-loop therefore must
 *     *not* be accumulated into the ymm accumulators: it now goes into the
 *     dedicated scalar-only registers xmm9..xmm12 and is added after the
 *     vector reduction.  (Previously vaddsd into the accumulators destroyed
 *     lanes 2..3 of every vector chunk followed by a tail - the old failure.)
 *   - ymm14/ymm15 (alpha/beta broadcasts) are only ever source operands, so
 *     the VEX.128 upper-half zeroing can never destroy them.
 *   - All reads stay inside the rows of A (vector chunks of 4 doubles plus a
 *     scalar tail of m&3 elements), so no load can go past the end of A.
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

        /* alpha / beta broadcast to all 4 lanes of ymm14 / ymm15 ---------- */
        subq    $16, %rsp
        vmovsd  %xmm0, (%rsp)                  /* alpha                     */
        vmovsd  %xmm1, 8(%rsp)                 /* beta                      */
        vbroadcastsd (%rsp), %ymm14            /* ymm14 = {alpha x 4}        */
        vbroadcastsd 8(%rsp), %ymm15           /* ymm15 = {beta  x 4}        */
        addq    $16, %rsp

        /* bookkeeping ------------------------------------------------------ */
        movq    %rdi, %r15                      /* r15 = n                   */
        movq    %rsi, %rbx                      /* rbx = m                   */
        movq    %rdi, %r13
        shlq    $3, %r13                        /* r13 = 8*n : row stride of C */
        movq    %rsi, %r12
        shlq    $3, %r12                        /* r12 = 8*m : row stride of A */
        movq    %rcx, %r14                      /* r14 = A base              */
        movq    %rcx, %rbp                      /* rbp = &A[i][0]            */
        movq    %rdx, %rdi                      /* rdi = &C[i][0]            */

        testq   %r15, %r15
        jz      .Ldone
        xorl    %esi, %esi                      /* columns remaining counter  */

        /* ===== outer loop over rows i ==================================== */
.Louter:
        incq    %rsi                            /* rsi = i+1 cols (j = 0..i) */
        movq    %rdi, %rdx                      /* rdx = &C[i][j]            */
        movq    %r14, %r8                       /* r8  = &A[j][0]            */

        /* ---- four columns per iteration (j+3 <= i) --------------------- */
.Lblk:
        cmpq    $4, %rsi
        jb      .Lcoltest

        leaq    (%r8,%r12), %r9                 /* &A[j+1][0]                */
        leaq    (%r9,%r12), %r10                /* &A[j+2][0]                */
        leaq    (%r10,%r12), %r11               /* &A[j+3][0]                */

        vxorpd  %ymm0, %ymm0, %ymm0             /* vector part of the dots   */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm9, %ymm9, %ymm9             /* scalar tail of the dots   */
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12

        xorq    %rax, %rax                      /* byte offset in the rows    */
        movq    %rbx, %rcx
        shrq    $2, %rcx                        /* m>>2 complete 32 b chunks  */
        jz      .Lblk_tail

        .p2align 4
.Lblk_k:
        vmovupd (%rbp,%rax), %ymm4              /* A[i][k..k+3]               */
        vmovupd (%r8,%rax), %ymm5               /* A[j][k..k+3]               */
        vmovupd (%r9,%rax), %ymm6
        vmovupd (%r10,%rax), %ymm7
        vmovupd (%r11,%rax), %ymm8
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

        /* scalar tail: (m & 3) elements, strictly inside the row ---------- */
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
        vaddsd  %xmm5, %xmm9, %xmm9             /* scalar-only accumulator   */
        vmulsd  %xmm6, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm7, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm11, %xmm11
        vmulsd  %xmm8, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm12, %xmm12
        addq    $8, %rax
        decq    %rcx
        jnz     .Lblk_tail_loop

        /* reduce each accumulator, add its tail, multiply by alpha -------- */
.Lblk_red:
        vextractf128 $1, %ymm0, %xmm4           /* [a2,a3]                    */
        vaddpd  %xmm4, %xmm0, %xmm0             /* [a0+a2, a1+a3]             */
        vmovhlps %xmm0, %xmm0, %xmm4            /* xmm4[0] = a1+a3            */
        vaddsd  %xmm4, %xmm0, %xmm0             /* xmm0[0] = a0+a1+a2+a3      */
        vaddsd  %xmm9, %xmm0, %xmm0             /* + scalar tail              */
        vmulsd  %xmm14, %xmm0, %xmm0            /* alpha * sum0               */

        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm4, %xmm1, %xmm1
        vmovhlps %xmm1, %xmm1, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm10, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1

        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vmovhlps %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm11, %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmovhlps %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm12, %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3

        /* C[i][j..j+3] = alpha*sum + beta*C[i][j..j+3]  (j+3 <= i) ------- */
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdx)

        vmovsd  8(%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rdx)

        vmovsd  16(%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmovsd  %xmm5, 16(%rdx)

        vmovsd  24(%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmovsd  %xmm5, 24(%rdx)

        addq    $32, %rdx                       /* next four columns         */
        leaq    (%r11,%r12), %r8                /* &A[j+4][0]                */
        subq    $4, %rsi
        jmp     .Lblk

        /* ---- single columns (0..3 left per row) ------------------------ */
.Lcoltest:
        testq   %rsi, %rsi
        jz      .Lrownext

        .p2align 4
.Lcol:
        vxorpd  %ymm0, %ymm0, %ymm0             /* two accumulation chains    */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm9, %ymm9, %ymm9             /* scalar tail accumulator    */
        xorq    %rax, %rax
        movq    %rbx, %rcx
        shrq    $2, %rcx
        jz      .Lcol_tail

        testb   $1, %cl                         /* odd chunk count -> peel    */
        jz      .Lcol_pairs
        vmovupd (%rbp,%rax), %ymm2
        vmovupd (%r8,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        decq    %rcx
        jz      .Lcol_tail

.Lcol_pairs:
        shrq    $1, %rcx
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
        movq    %rbx, %rcx
        andq    $3, %rcx
        jz      .Lcol_red
.Lcol_tail_loop:
        vmovsd  (%rbp,%rax), %xmm2
        vmovsd  (%r8,%rax), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm9, %xmm9             /* scalar-only accumulator   */
        addq    $8, %rax
        decq    %rcx
        jnz     .Lcol_tail_loop

        /* reduce both chains, add the tail, multiply by alpha ------------ */
.Lcol_red:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vmovhlps %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm1
        vmovhlps %xmm1, %xmm1, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1

        vaddsd  %xmm1, %xmm0, %xmm0             /* both chains together      */
        vaddsd  %xmm9, %xmm0, %xmm0             /* + scalar tail             */
        vmulsd  %xmm14, %xmm0, %xmm0            /* alpha * sum               */

        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)

        addq    $8, %rdx                        /* next column               */
        addq    %r12, %r8                       /* next row of A             */
        decq    %rsi
        jnz     .Lcoltest

        /* ---- next row of C/A ------------------------------------------ */
.Lrownext:
        addq    %r12, %rbp                      /* &A[i+1][0]                */
        addq    %r13, %rdi                      /* &C[i+1][0]                */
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
