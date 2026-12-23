/* call-id: 886848 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   for i = 0 .. m-1 (increasing):
 *       for j = 0 .. n-1:
 *           B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * A is m x m unit lower triangular, row-major; only the entries strictly
 * below the diagonal (A[k][i] with k > i) are ever read.  B is m x n,
 * row-major, updated in place.  Row i only reads rows k > i, and those
 * rows have not been modified yet, so no temporary storage is needed.
 *
 * System V AMD64 ABI (GNU as, AT&T syntax):
 *     m -> %rdi   n -> %rsi   alpha -> %xmm0   A -> %rdx   B -> %rcx
 *
 * alpha is kept broadcast in %ymm15/%xmm15 for the entire routine.  It
 * must NOT live in %xmm0, because %ymm0 is reused as an accumulator
 * (this was the bug: the scalar tail loop multiplied by the clobbered
 * %xmm0 instead of %xmm15).
 *
 * Columns are processed with 256-bit AVX vectors (4 doubles): first 16
 * columns per iteration (4 accumulators), then single 4-column vectors,
 * then a scalar loop for the last 0..3 columns.  The multiply by alpha
 * is applied when storing each block.
 */

        .section .text
        .p2align 4
        .globl trmm
        .type trmm, @function

trmm:
        pushq %rbx                     /* callee-saved registers we use */
        pushq %r12
        pushq %r14
        pushq %r15
        subq  $24, %rsp                /* scratch slot for alpha (keeps rsp 16-aligned) */

        /* %ymm15 = alpha broadcast to all 4 lanes; %xmm15 = alpha */
        vmovsd %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm15

        movq  %rsi, %r9                /* r9  = n                            */
        movq  %rsi, %r14
        shlq  $3, %r14                 /* r14 = 8*n  (B row stride)          */
        movq  %rdi, %r15
        shlq  $3, %r15                 /* r15 = 8*m  (A row stride)          */
        movq  %rdi, %r8                /* r8  = number of rows to process    */
        movq  %rcx, %r10               /* r10 = &B[i*n]     (current row)    */
        movq  %rdx, %r12               /* r12 = &A[i*m+i]   (diag element)   */
        movq  %rdi, %rdx
        subq  $1, %rdx                 /* rdx = m-1-i (number of k values)   */

.Lrow:
        /* --------------------------------------------------------- */
        /* Phase 1: blocks of 16 columns (4 independent accumulators) */
        /* --------------------------------------------------------- */
        movq  %r9, %rbx
        shrq  $4, %rbx                 /* floor(n/16) iterations */
        movq  %r10, %r11               /* r11 = column pointer within row i */
        testq %rbx, %rbx
        jz    .Lmed
.L16:
        vpxor  %ymm0, %ymm0, %ymm0     /* acc0..acc3 = 0 */
        vpxor  %ymm1, %ymm1, %ymm1
        vpxor  %ymm2, %ymm2, %ymm2
        vpxor  %ymm3, %ymm3, %ymm3
        leaq   (%r12,%r15), %rax       /* rax = &A[(i+1)*m + i] */
        leaq   (%r11,%r14), %rsi       /* rsi = &B[(i+1)*n + j] */
        movq   %rdx, %rcx              /* rcx = k-loop counter */
        testq  %rcx, %rcx
        jz     .L16kd
        .p2align 4
.L16k:
        vbroadcastsd (%rax), %ymm4     /* A[k][i] in all lanes */
        vmovupd (%rsi), %ymm5          /* B[k][j .. j+3] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm6        /* B[k][j+4 .. j+7] */
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd 64(%rsi), %ymm5        /* B[k][j+8 .. j+11] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rsi), %ymm6        /* B[k][j+12 .. j+15] */
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq   %r15, %rax              /* next k: A row stride */
        addq   %r14, %rsi              /* next k: B row stride */
        decq   %rcx
        jnz    .L16k
.L16kd:
        /* B[i][j .. j+15] = alpha * (B[i][j .. j+15] + acc) */
        vmovupd (%r11), %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, (%r11)
        vmovupd 32(%r11), %ymm5
        vaddpd  %ymm1, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, 32(%r11)
        vmovupd 64(%r11), %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, 64(%r11)
        vmovupd 96(%r11), %ymm5
        vaddpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, 96(%r11)
        addq   $128, %r11
        decq   %rbx
        jnz    .L16

        /* --------------------------------------------------------- */
        /* Phase 2: remaining full 4-column vector blocks             */
        /* --------------------------------------------------------- */
.Lmed:
        movq  %r9, %rbx
        andq  $15, %rbx                /* columns left over from phase 1 */
        shrq  $2, %rbx                 /* number of full 4-column blocks */
        testq %rbx, %rbx
        jz    .Ltail
.Lmedloop:
        vpxor  %ymm0, %ymm0, %ymm0     /* acc = 0 */
        leaq   (%r12,%r15), %rax       /* rax = &A[(i+1)*m + i] */
        leaq   (%r11,%r14), %rsi       /* rsi = &B[(i+1)*n + j] */
        movq   %rdx, %rcx
        testq  %rcx, %rcx
        jz     .Lmedkd
        .p2align 4
.Lmedk:
        vbroadcastsd (%rax), %ymm4     /* A[k][i] in all lanes */
        vmovupd (%rsi), %ymm5          /* B[k][j .. j+3] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq   %r15, %rax
        addq   %r14, %rsi
        decq   %rcx
        jnz    .Lmedk
.Lmedkd:
        vmovupd (%r11), %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5    /* B + sum */
        vmulpd  %ymm15, %ymm5, %ymm5   /* * alpha */
        vmovupd %ymm5, (%r11)
        addq   $32, %r11
        decq   %rbx
        jnz    .Lmedloop

        /* --------------------------------------------------------- */
        /* Phase 3: last 0..3 columns, scalar                         */
        /* --------------------------------------------------------- */
.Ltail:
        movq  %r9, %rdi
        andq  $3, %rdi
        testq %rdi, %rdi
        jz    .Lnext
.Ltailloop:
        vpxor  %xmm2, %xmm2, %xmm2     /* acc = 0 */
        leaq   (%r12,%r15), %rax       /* rax = &A[(i+1)*m + i] */
        leaq   (%r11,%r14), %rsi       /* rsi = &B[(i+1)*n + j] */
        movq   %rdx, %rcx
        testq  %rcx, %rcx
        jz     .Ltailkd
.Ltailk:
        vmovsd (%rax), %xmm1           /* A[k][i] */
        vmulsd (%rsi), %xmm1, %xmm1    /* * B[k][j] */
        vaddsd %xmm1, %xmm2, %xmm2
        addq   %r15, %rax
        addq   %r14, %rsi
        decq   %rcx
        jnz    .Ltailk
.Ltailkd:
        vmovsd (%r11), %xmm3           /* B[i][j] */
        vaddsd %xmm2, %xmm3, %xmm3     /* + sum */
        vmulsd %xmm15, %xmm3, %xmm3    /* * alpha  (alpha lives in %xmm15!) */
        vmovsd %xmm3, (%r11)
        addq   $8, %r11
        decq   %rdi
        jnz    .Ltailloop

        /* --------------------------------------------------------- */
        /* Advance to the next row of B                               */
        /* --------------------------------------------------------- */
.Lnext:
        addq  %r14, %r10               /* row base: &B[i*n] -> &B[(i+1)*n] */
        leaq  8(%r12,%r15), %r12       /* &A[i*m+i] -> &A[(i+1)*m+(i+1)] */
        decq  %rdx                     /* one fewer k for the next row */
        decq  %r8
        jnz   .Lrow

        addq  $24, %rsp
        popq  %r15
        popq  %r14
        popq  %r12
        popq  %rbx
        ret

        .size trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
