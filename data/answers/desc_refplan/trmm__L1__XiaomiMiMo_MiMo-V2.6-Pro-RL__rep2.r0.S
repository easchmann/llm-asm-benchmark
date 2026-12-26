/* trmm: B <- alpha * A * B  (A unit lower triangular, row-major)
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * SysV: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Result row i = alpha * ( B row i + sum_{k=i+1..m-1} A[k][i] * B row k ).
 * Rows are processed in increasing i, so rows k > i are still untouched
 * when row i is computed and the update is done in place.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12

        /* r12 = largest multiple of 4 <= n  (end of the vector part) */
        movq    %rsi, %r12
        andq    $-4, %r12

        /* ymm0 = alpha broadcast; lane 0 (xmm0) keeps alpha for scalar code */
        vbroadcastsd %xmm0, %ymm0

        xorl    %r9d, %r9d              /* r9 = i = 0                       */
        movq    %rcx, %r8               /* r8 = &B[i][0]                    */

.Lrow_loop:
        cmpq    %rdi, %r9
        jge     .Ldone

        /* ---- setup of the k loop for row i ---------------------------- */
        leaq    1(%r9), %r11            /* r11 = k = i + 1                  */
        leaq    (%r8,%rsi,8), %r10      /* r10 = &B[k][0]                   */
        leaq    1(%r9), %rax            /* rax = &A[k][i] =                 */
        imulq   %rdi, %rax              /*   A + 8*((i+1)*m + i)            */
        addq    %r9, %rax
        leaq    (%rdx,%rax,8), %rax

        cmpq    %rdi, %r11
        jge     .Lscale                 /* i == m-1: single row, no k loop  */

.Lk_loop:
        vbroadcastsd (%rax), %ymm2      /* ymm2 = A[k][i]                   */

        xorl    %ebx, %ebx              /* j = 0                            */
        testq   %r12, %r12
        jz      .Lk_scalar

.Lk_vec:
        vmovupd (%r10,%rbx,8), %ymm3    /* B[k][j..j+3]                     */
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  (%r8,%rbx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rbx,8)     /* B[i][j..j+3] += A[k][i]*B[k][..] */
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lk_vec

.Lk_scalar:
        cmpq    %rsi, %rbx
        jge     .Lk_next
.Lk_sca_loop:
        vmovsd  (%r10,%rbx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm4
        vaddsd  (%r8,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lk_sca_loop

.Lk_next:
        incq    %r11                    /* k++                              */
        leaq    (%r10,%rsi,8), %r10     /* next row of B (stride n)         */
        leaq    (%rax,%rdi,8), %rax     /* next A[k][i] (stride 8*m)        */
        cmpq    %rdi, %r11
        jl      .Lk_loop

        /* ---- scale row i by alpha ------------------------------------ */
.Lscale:
        xorl    %ebx, %ebx
        testq   %r12, %r12
        jz      .Lscale_scalar

.Lscale_vec:
        vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lscale_vec

.Lscale_scalar:
        cmpq    %rsi, %rbx
        jge     .Lnext_row
.Lscale_sca_loop:
        vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lscale_sca_loop

.Lnext_row:
        incq    %r9                     /* i++                              */
        leaq    (%r8,%rsi,8), %r8       /* next row of B                    */
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
