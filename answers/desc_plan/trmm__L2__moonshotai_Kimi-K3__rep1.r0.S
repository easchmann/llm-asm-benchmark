/*
 * trmm: B = alpha * A^T * B
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A is m x m unit lower triangular (diagonal assumed 1, never read;
 * only entries A[k][i] with k > i are used). B is m x n, row-major,
 * overwritten in place. A and B do not overlap.
 *
 * Per row i:  B[i][:] <- alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i]*B[k][:] )
 * Rows processed in ascending i so every read of B[k][:] (k > i) happens
 * before that row is overwritten; B[i][j] is loaded before its store.
 *
 * System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 *
 * Register use:
 *   rbx = i (row index)          rbp = &B[i][0]
 *   r12 = m                      r13 = n
 *   r14 = 8*n (B row stride)     r15 = 8*m (A row stride)
 *   rdx = &A[i+1][i], steps by 8*(m+1) per row
 *   rcx = kcount = m-1-i         rsi = 8*(n & ~3) (vector-loop byte limit)
 *   r8  = j byte offset          r9  = running k count
 *   r10 = running A pointer      r11 = running B row-k pointer
 *   ymm0 = alpha x4 (xmm0 low lane = alpha for the scalar tail)
 *   ymm1/xmm1 = accumulator, ymm2/xmm2, ymm3 = scratch
 */
    .text
    .p2align 4
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    leaq    0(,%rsi,8), %r14    /* r14 = 8*n : B row stride in bytes */
    leaq    0(,%rdi,8), %r15    /* r15 = 8*m : A row stride in bytes */

    andq    $-4, %rsi
    leaq    0(,%rsi,8), %rsi    /* rsi = 8*(n & ~3) : vector loop byte limit */

    movq    %rcx, %rbp          /* rbp = &B[0][0], start of row i */
    addq    %r15, %rdx          /* rdx = &A[1][0], Astart for i = 0 */

    vbroadcastsd %xmm0, %ymm0   /* alpha in all four lanes (AVX2 reg form) */

    xorl    %ebx, %ebx          /* i = 0 */

.Louter_loop:
    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx                /* rcx = kcount = m - 1 - i */

    xorl    %r8d, %r8d          /* r8 = j byte offset = 0 */

/* ---- vector j loop: 4 columns per iteration ---- */
.Ljvec_check:
    cmpq    %rsi, %r8
    jae     .Ljtail_check       /* skipped entirely when n < 4 */

    vmovupd (%rbp,%r8), %ymm1   /* acc = B[i][j..j+3] (unit diagonal term) */

    movq    %rcx, %r9           /* k iterations remaining */
    movq    %rdx, %r10          /* r10 -> A[k][i], k = i+1 */
    leaq    (%rbp,%r14), %r11   /* r11 -> B[k][0], k = i+1 */
    testq   %r9, %r9
    je      .Lkvec_done         /* nothing to accumulate on last row */

.Lkvec_loop:
    vbroadcastsd (%r10), %ymm2          /* A[k][i] (strictly lower) */
    vmulpd  (%r11,%r8), %ymm2, %ymm3    /* A[k][i] * B[k][j..j+3] */
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    %r15, %r10                  /* next k: A row stride */
    addq    %r14, %r11                  /* next k: B row stride */
    decq    %r9
    jne     .Lkvec_loop
.Lkvec_done:

    vmulpd  %ymm0, %ymm1, %ymm1         /* acc *= alpha */
    vmovupd %ymm1, (%rbp,%r8)           /* store B[i][j..j+3] */

    addq    $32, %r8
    jmp     .Ljvec_check

/* ---- scalar tail: remaining n & 3 columns ---- */
.Ljtail_check:
    cmpq    %r14, %r8
    jae     .Lrow_done          /* skipped when n % 4 == 0 */

    vmovsd  (%rbp,%r8), %xmm1   /* acc = B[i][j] */

    movq    %rcx, %r9
    movq    %rdx, %r10
    leaq    (%rbp,%r14), %r11
    testq   %r9, %r9
    je      .Lktail_done

.Lktail_loop:
    vmovsd  (%r10), %xmm2               /* A[k][i] */
    vmulsd  (%r11,%r8), %xmm2, %xmm2    /* A[k][i] * B[k][j] */
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    %r15, %r10
    addq    %r14, %r11
    decq    %r9
    jne     .Lktail_loop
.Lktail_done:

    vmulsd  %xmm0, %xmm1, %xmm1         /* low lane of ymm0 is still alpha */
    vmovsd  %xmm1, (%rbp,%r8)           /* store B[i][j] */

    addq    $8, %r8
    jmp     .Ljtail_check

/* ---- advance to next row ---- */
.Lrow_done:
    addq    %r14, %rbp                  /* &B[i+1][0] */
    leaq    8(%rdx,%r15), %rdx          /* &A[i+2][i+1] = old + 8*(m+1) */
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Louter_loop                /* i < m (m >= 1, runs at least once) */

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
