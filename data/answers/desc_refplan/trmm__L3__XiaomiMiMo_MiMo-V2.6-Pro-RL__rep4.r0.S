/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B <- alpha * (A^T * B)
 *
 * A : m x m, row-major, unit lower triangular (A[i][i] == 1).
 *     Only A[k][i] with k > i is read; everything else is ignored.
 * B : m x n, row-major, read and overwritten in place.
 *
 *   (A^T * B)[i][j] = sum_{k>=i} A[k][i] * B[k][j]
 *                   = B[i][j] + sum_{k>i} A[k][i] * B[k][j]
 *
 * Rows of B are processed for i = 0 .. m-1 in increasing order, so when row i
 * is written every row k > i still holds its original value.
 *
 * Register usage (System V: m/rdi, n/rsi, alpha/xmm0, A/rdx, B/rcx):
 *   rdi  = m                                     (kept)
 *   rsi  = 8*n      row stride of B
 *   r8   = &B[i][0]
 *   r10  = &B[k][0]
 *   r11  = B + 8*n*m   one past the end of B (bound of both row loops)
 *   rdx  = &A[i][i]    (starts at A)
 *   rax  = &A[k][i]    (starts at &A[i+1][i], steps 8*m)
 *   r13  = 8*m         row stride of A
 *   r12  = 8*(n & ~3)  byte offset where the scalar tail starts
 *   rbx  = byte offset inside the current row
 *   ymm0 = alpha broadcast,  ymm1 = A[k][i] broadcast
 *   ymm2/ymm3 (xmm2/xmm3) = temporaries
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        vbroadcastsd %xmm0, %ymm0           /* ymm0 = alpha, alpha, alpha, alpha */

        movq    %rdi, %r13
        shlq    $3, %r13                    /* r13 = 8*m  (row stride of A)       */

        movq    %rsi, %r11
        imulq   %rdi, %r11                  /* r11 = n*m                          */
        leaq    (%rcx,%r11,8), %r11         /* r11 = B + 8*n*m  (end of B)        */

        shlq    $3, %rsi                    /* rsi = 8*n  (row stride of B)       */
        movq    %rsi, %r12
        andq    $-32, %r12                  /* r12 = 8*(n & ~3)                   */

        movq    %rcx, %r8                   /* r8 = &B[0][0]                      */
        /* rdx = &A[0][0] = q_0                                            */

        .p2align 4
.Lrow:
        cmpq    %r11, %r8
        jae     .Ldone                      /* all rows of B processed            */

        leaq    (%rdx,%r13), %rax           /* rax = &A[i+1][i]                   */
        leaq    (%r8,%rsi), %r10            /* r10 = &B[i+1][0]                   */

        .p2align 4
.Lk:
        cmpq    %r11, %r10
        jae     .Lscale                     /* no k > i left                      */

        vbroadcastsd (%rax), %ymm1          /* ymm1 = A[k][i] x 4                 */

        xorl    %ebx, %ebx
        testq   %r12, %r12
        jz      .Lk_tail

        .p2align 4
.Lk_vec:                                    /* B[i][j] += A[k][i] * B[k][j]       */
        vmovups (%r8,%rbx), %ymm2
        vmovups (%r10,%rbx), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovups %ymm2, (%r8,%rbx)
        addq    $32, %rbx
        cmpq    %r12, %rbx
        jb      .Lk_vec

.Lk_tail:
        cmpq    %rsi, %rbx
        jae     .Lk_next
        .p2align 4
.Lk_scal:                                   /* n mod 4 remaining columns          */
        vmovsd  (%r8,%rbx), %xmm2
        vmovsd  (%r10,%rbx), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rbx)
        addq    $8, %rbx
        cmpq    %rsi, %rbx
        jb      .Lk_scal

.Lk_next:
        addq    %r13, %rax                  /* next A[k+1][i]                     */
        addq    %rsi, %r10                  /* next row of B                      */
        jmp     .Lk

        .p2align 4
.Lscale:                                    /* B[i][j] *= alpha                   */
        xorl    %ebx, %ebx
        testq   %r12, %r12
        jz      .Ls_tail

        .p2align 4
.Ls_vec:
        vmovups (%r8,%rbx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovups %ymm2, (%r8,%rbx)
        addq    $32, %rbx
        cmpq    %r12, %rbx
        jb      .Ls_vec

.Ls_tail:
        cmpq    %rsi, %rbx
        jae     .Lrow_next
        .p2align 4
.Ls_scal:
        vmovsd  (%r8,%rbx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rbx)
        addq    $8, %rbx
        cmpq    %rsi, %rbx
        jb      .Ls_scal

.Lrow_next:
        addq    %rsi, %r8                   /* next row of B: &B[i+1][0]          */
        leaq    8(%rdx,%r13), %rdx           /* q_{i+1} = &A[i+1][i+1]             */
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
