/* ------------------------------------------------------------------ */
/* long lu(long n, double *A, long *ipiv)                             */
/*                                                                    */
/* LU factorization with partial pivoting (LAPACK dgetrf-style):      */
/*     P A = L U,  overwrites A with L (below diag) and U.            */
/* rdi = n, rsi = A (n x n, row-major), rdx = ipiv (long[n], out).    */
/* Returns 0, or k+1 for the first step k with a zero pivot.          */
/* ------------------------------------------------------------------ */

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12                /* r12 = n                       */
    movq    %rsi, %r13                /* r13 = A                       */
    movq    %rdx, %r14                /* r14 = ipiv                    */
    leaq    0(,%rdi,8), %rbp          /* rbp = row stride in bytes     */
    movabsq $0x7fffffffffffffff, %rdx /* rdx = |x| bit mask            */
    xorl    %ebx, %ebx                /* rbx = return value            */
    xorl    %r15d, %r15d              /* r15 = k                       */

.Louter:
    cmpq    %r12, %r15
    jge     .Ldone

    /* rcx = &A[k*n] = row k */
    movq    %r15, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax), %rcx

    /* -------- pivot search -------- */
    /* p = smallest i >= k with max |A[i][k]|.                         */
    /* |double| compares like its masked bit pattern (non-NaN input).  */
    movq    (%rcx,%r15,8), %rax
    andq    %rdx, %rax                /* rax = current max             */
    movq    %r15, %r8                 /* r8  = p                       */
    leaq    1(%r15), %r9              /* i = k+1                       */
    leaq    (%rcx,%r15,8), %r10
    addq    %rbp, %r10                /* r10 = &A[i][k]                */
    cmpq    %r12, %r9
    jge     .Lhave_pivot
    .p2align 4
.Lsearch:
    movq    (%r10), %r11
    andq    %rdx, %r11
    cmpq    %rax, %r11
    jbe     1f                        /* keep first index on ties      */
    movq    %r11, %rax
    movq    %r9, %r8
1:
    addq    %rbp, %r10
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lsearch

.Lhave_pivot:
    movq    %r8, (%r14,%r15,8)        /* ipiv[k] = p                   */

    /* max == 0  <=>  pivot == +-0.0: column k, rows k..n-1 all zero   */
    testq   %rax, %rax
    jnz     .Lnonsingular
    testq   %rbx, %rbx                /* record only the first bad k   */
    jnz     .Lnext_k
    leaq    1(%r15), %rbx
    jmp     .Lnext_k                  /* no interchange, no division   */

    /* -------- interchange rows k and p -------- */
.Lnonsingular:
    cmpq    %r15, %r8
    je      .Lnoswap
    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax), %r10         /* r10 = row p                   */
    movq    %r12, %r11
    andq    $-4, %r11                 /* vector bound (multiple of 4)  */
    xorl    %r9d, %r9d                /* j = 0                         */
    .p2align 4
.Lswap4:
    cmpq    %r11, %r9
    jge     .Lswap1
    vmovupd (%rcx,%r9,8), %ymm0
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd %ymm1, (%rcx,%r9,8)
    vmovupd %ymm0, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lswap4
.Lswap1:
    cmpq    %r12, %r9
    jge     .Lnoswap
    movq    (%rcx,%r9,8), %rax
    movq    (%r10,%r9,8), %rdi
    movq    %rdi, (%rcx,%r9,8)
    movq    %rax, (%r10,%r9,8)
    incq    %r9
    jmp     .Lswap1
.Lnoswap:

    /* -------- scale column: A[i][k] /= A[k][k], i = k+1..n-1 -------- */
    vmovsd  (%rcx,%r15,8), %xmm0      /* pivot                         */
    leaq    (%rcx,%r15,8), %r10
    addq    %rbp, %r10                /* &A[k+1][k]                    */
    leaq    1(%r15), %r9              /* i = k+1                       */
    .p2align 4
.Ldivloop:
    cmpq    %r12, %r9
    jge     .Ldiv_done
    vmovsd  (%r10), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    %rbp, %r10
    incq    %r9
    jmp     .Ldivloop
.Ldiv_done:

    /* -------- trailing update: A[i][j] -= A[i][k] * A[k][j] -------- */
    leaq    1(%r15), %r9              /* i = k+1                       */
    cmpq    %r12, %r9
    jge     .Lnext_k
    movq    %r9, %r10
    imulq   %rbp, %r10
    addq    %r13, %r10                /* r10 = row i                   */
    movq    %r12, %r11
    subq    $3, %r11                  /* 4-wide loop: j < n-3          */
    movq    %r12, %r8
    subq    $7, %r8                   /* 8-wide loop: j < n-7          */
    .p2align 4
.Lrowloop:
    vbroadcastsd (%r10,%r15,8), %ymm1 /* ymm1 = m = A[i][k] (scaled)   */
    leaq    1(%r15), %rax             /* j = k+1                       */
    .p2align 4
.Lvec8:
    cmpq    %r8, %rax
    jge     .Lvec4
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%rax,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rax,8)
    vmovupd 32(%rcx,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd 32(%r10,%rax,8), %ymm5
    vsubpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 32(%r10,%rax,8)
    addq    $8, %rax
    jmp     .Lvec8
.Lvec4:
    cmpq    %r11, %rax
    jge     .Lscalar
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%rax,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Lvec4
.Lscalar:
    cmpq    %r12, %rax
    jge     .Lrow_next
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r10,%rax,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rax,8)
    incq    %rax
    jmp     .Lscalar
.Lrow_next:
    addq    %rbp, %r10
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lrowloop

.Lnext_k:
    incq    %r15
    jmp     .Louter

.Ldone:
    vzeroupper
    movq    %rbx, %rax                /* return value                  */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
