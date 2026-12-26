/* call-id: 172865 */
        .text
        .globl  trmm
        .type   trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * B is m x n row-major, A is m x m row-major unit lower triangular.
 * Result: B(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )
 *
 * Rows are updated with i ascending: row i only reads rows k > i,
 * which have not yet been written, so an in-place sweep is correct.
 */

trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm15       /* alpha in all lanes */

        movq    %rdi, %r8                /* m */
        movq    %rsi, %r9                /* n */
        movq    %rdx, %r10               /* A base */
        movq    %rcx, %r11               /* B base */

        movq    %r9, %r12
        shlq    $3, %r12                 /* sb = n*8  (B row stride) */
        movq    %r8, %r13
        shlq    $3, %r13                 /* sa = m*8  (A row stride) */

        movq    %r9, %rdx
        andq    $-4, %rdx                /* n4 = n & ~3 */
        movq    %rdx, -8(%rsp)           /* stash n4 below our frame */

        xorq    %rbx, %rbx               /* i = 0 */
        movq    %r11, %r14               /* &B[i*n] */

.Lrow:
        /* rbp = &A[(i+1)*m + i] : start of column i, one row below diag */
        leaq    1(%rbx), %rax
        imulq   %r13, %rax
        addq    %r10, %rax
        leaq    (%rax,%rbx,8), %rbp

        /* r15 = count of k in (i, m-1] = m-1-i */
        movq    %r8, %r15
        subq    %rbx, %r15
        decq    %r15

        xorq    %rcx, %rcx               /* j = 0 */
        movq    -8(%rsp), %rdx           /* n4 */
        testq   %rdx, %rdx
        je      .Lscalar_check

/* ---------- vector block: 4 columns at a time ---------- */
.Lvec:
        vmovupd (%r14,%rcx,8), %ymm0     /* acc = B[i][j..j+3] */
        testq   %r15, %r15
        jle     .Lvec_store

        movq    %r15, %rax               /* k iterations */
        movq    %rbp, %rsi               /* &A[k][i] */
        leaq    (%r14,%r12), %rdi
        leaq    (%rdi,%rcx,8), %rdi      /* &B[k][j] */

.Lvec_k:
        vbroadcastsd (%rsi), %ymm1
        vmulpd  (%rdi), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %r13, %rsi
        addq    %r12, %rdi
        decq    %rax
        jne     .Lvec_k

.Lvec_store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rcx,8)
        addq    $4, %rcx
        cmpq    %rdx, %rcx
        jb      .Lvec

.Lscalar_check:
        cmpq    %r9, %rcx
        jae     .Lnext

/* ---------- scalar remainder ---------- */
.Lsca:
        vmovsd  (%r14,%rcx,8), %xmm0
        testq   %r15, %r15
        jle     .Lsca_store

        movq    %r15, %rax
        movq    %rbp, %rsi
        leaq    (%r14,%r12), %rdi
        leaq    (%rdi,%rcx,8), %rdi

.Lsca_k:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r13, %rsi
        addq    %r12, %rdi
        decq    %rax
        jne     .Lsca_k

.Lsca_store:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    %r9, %rcx
        jb      .Lsca

.Lnext:
        addq    %r12, %r14               /* next B row */
        incq    %rbx
        cmpq    %r8, %rbx
        jb      .Lrow

        vzeroupper
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
