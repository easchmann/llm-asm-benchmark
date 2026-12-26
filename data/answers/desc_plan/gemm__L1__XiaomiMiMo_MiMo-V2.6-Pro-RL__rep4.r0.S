/* gemm: C = alpha*A*B + beta*C
 * ni x nk matrix A, nk x nj matrix B, ni x nj matrix C, all row-major
 * doubles. x86-64 Linux, System V AMD64 ABI, GNU as (AT&T syntax).
 *
 * arguments:
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * register map:
 *   r9  = B base                (never written)
 *   rbx = 8*nj  (byte stride of a row of B and of C)
 *   r12 = nblk  = nj >> 2       (4-double blocks per row)
 *   r13 = rem   = nj & 3        (tail elements per row)
 *   r11 = 32*nblk               (byte offset of the tail region)
 *   r14 = C row cursor, r15 = A element cursor
 *   rsi = nk (after the prologue), rdi = remaining rows
 *   ymm1 = broadcast beta, xmm0/ymm0 = alpha untouched
 *   ymm2 = broadcast (alpha*A[i][k]), ymm3/ymm4 = work
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* row byte stride of B and C */
        movq    %rsi, %rbx
        shlq    $3, %rbx
        /* nj = 4*nblk + rem,  0 <= rem <= 3 */
        movq    %rsi, %r12
        shrq    $2, %r12
        movq    %rsi, %r13
        andq    $3, %r13
        /* byte offset of the tail region inside a row */
        movq    %r12, %r11
        shlq    $5, %r11
        /* nj is consumed; keep nk in rsi for per-row reloads */
        movq    %rdx, %rsi

        vbroadcastsd %xmm1, %ymm1

        movq    %rcx, %r14              /* C row cursor */
        movq    %r8,  %r15              /* A element cursor */

.Lrow:
        /* ---- stage 1: C[i][j] = beta * C[i][j] ---- */
        movq    %r14, %rcx
        movq    %r12, %rax
        testq   %rax, %rax
        jz      .Lbeta_tail
.Lbeta_blk:
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jnz     .Lbeta_blk

.Lbeta_tail:
        leaq    (%r14,%r11), %r10
        movq    %r13, %rax
        testq   %rax, %rax
        jz      .Lbeta_done
.Lbeta_s:
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)
        addq    $8, %r10
        decq    %rax
        jnz     .Lbeta_s
.Lbeta_done:

        /* ---- stage 2: k loop ---- */
        movq    %rsi, %rdx              /* nk */
        movq    %r9,  %r8               /* B row cursor = &B[k][0] */
.Lk:
        /* s = alpha * A[i][k] */
        vmovsd  (%r15), %xmm2
        addq    $8, %r15
        vmulsd  %xmm0, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2

        /* vector part: 4 doubles per block */
        movq    %r12, %rax
        testq   %rax, %rax
        jz      .Lk_tail
        movq    %r14, %rcx
        movq    %r8,  %r10
.Lk_blk:
        vmovupd (%rcx), %ymm3
        vmovupd (%r10), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%rcx)
        addq    $32, %rcx
        addq    $32, %r10
        decq    %rax
        jnz     .Lk_blk

        /* scalar tail: rem elements */
.Lk_tail:
        leaq    (%r14,%r11), %rcx
        leaq    (%r8,%r11), %r10
        movq    %r13, %rax
        testq   %rax, %rax
        jz      .Lk_tail_done
.Lk_s:
        vmovsd  (%rcx), %xmm3
        vmovsd  (%r10), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm3
        vmovsd  %xmm3, (%rcx)
        addq    $8, %rcx
        addq    $8, %r10
        decq    %rax
        jnz     .Lk_s
.Lk_tail_done:
        addq    %rbx, %r8               /* next row of B */
        decq    %rdx
        jnz     .Lk

        addq    %rbx, %r14              /* next row of C; r15 already at A[i+1][0] */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section        .note.GNU-stack,"",@progbits
