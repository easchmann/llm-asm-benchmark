/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * B := alpha * A^T * B
 *   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, is used)
 *   B : m x n, row-major, overwritten in place
 *
 * Row i of the result:
 *   out_row_i = alpha * ( B_row_i + sum_{k=i+1..m-1} A[k][i] * B_row_k )
 * Rows are processed from i = 0 upwards, so rows k > i are still untouched
 * when row i is updated and everything can be done in place.
 *
 * Registers (System V): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 *   r8  = &B[i][0]        (current output row)
 *   r10 = &B[k][0]        (source row of the kernel)
 *   r9  = &B[m][0]        (one past the last row; end marker)
 *   r11 = &A[i+1][i]      (start of the A column used by row i, stride 8*(m+1))
 *   rax = &A[k][i]        (walks down that column, stride 8*m)
 *   rcx = 8*m, rdx = 8*(m+1), rsi = n, r12 = n & ~3, rbx = j
 *   ymm0 = alpha broadcast, ymm1 = A[k][i] broadcast
 *
 * A "unit" diagonal is used implicitly: row i itself is added with factor 1.
 * Entries of A with k <= i are never read.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd %xmm0, %ymm0              # ymm0 = alpha in all lanes

        movq    %rsi, %r12
        andq    $-4, %r12                      # r12 = n & ~3 (vector length)

        movq    %rsi, %r9
        imulq   %rdi, %r9                      # r9 = n*m
        leaq    (%rcx,%r9,8), %r9              # r9 = &B[m][0]
        movq    %rcx, %r8                      # r8 = &B[0][0]

        leaq    (%rdx,%rdi,8), %r11            # r11 = &A[1][0]  = &A[i+1][i]
        leaq    (,%rdi,8), %rcx                # rcx = 8*m   (A column stride)
        leaq    8(%rcx), %rdx                  # rdx = 8*(m+1)

/* ------------------------------------------------------------------ */
/* loop over rows i = 0 .. m-1                                         */
/* ------------------------------------------------------------------ */
.Lrow:
        movq    %r11, %rax                     # rax = &A[i+1][i]
        leaq    (%r8,%rsi,8), %r10             # r10 = &B[i+1][0]

/* ---- kernel: for k = i+1 .. m-1 : row_i += A[k][i] * row_k -------- */
.Lk:
        cmpq    %r10, %r9
        je      .Lscale                        # no rows left below i

        vbroadcastsd (%rax), %ymm1             # ymm1 = A[k][i]

        xorl    %ebx, %ebx                     # j = 0
.Lvec:
        cmpq    %r12, %rbx
        jae     .Lsclr
        vmovupd (%r8,%rbx,8), %ymm2
        vmovupd (%r10,%rbx,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm2
        vmovupd %ymm2, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lvec

.Lsclr:
        cmpq    %rsi, %rbx
        jae     .Lknext
        vmovsd  (%r8,%rbx,8), %xmm2
        vmovsd  (%r10,%rbx,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm2
        vmovsd  %xmm2, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lsclr

.Lknext:
        addq    %rcx, %rax                     # next element down column i
        leaq    (%r10,%rsi,8), %r10            # next row k
        jmp     .Lk

/* ---- row i := alpha * row_i -------------------------------------- */
.Lscale:
        xorl    %ebx, %ebx
.Lsvec:
        cmpq    %r12, %rbx
        jae     .Lssclr
        vmulpd  (%r8,%rbx,8), %ymm0, %ymm2
        vmovupd %ymm2, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lsvec

.Lssclr:
        cmpq    %rsi, %rbx
        jae     .Lnextrow
        vmovsd  (%r8,%rbx,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lssclr

/* ---- advance to the next row ------------------------------------- */
.Lnextrow:
        addq    %rdx, %r11                     # r11 = &A[i+2][i+1]
        leaq    (%r8,%rsi,8), %r8              # r8 = &B[i+1][0]
        cmpq    %r9, %r8
        jb      .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
