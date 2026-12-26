/*
 * long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n          (n >= 1)
 *   rsi = A          (n x n, row-major, in/out)
 *   rdx = ipiv       (n longs, output)
 *   returns: 0 on success, or k+1 for the first zero pivot at step k
 *
 * Unblocked right-looking LU with partial pivoting (LAPACK dgetf2
 * semantics):
 *   for k = 0 .. n-1:
 *     jp   = smallest i >= k maximizing |A[i][k]|
 *     ipiv[k] = jp
 *     if A[jp][k] != 0:
 *        swap rows k and jp (all n columns)
 *        A[i][k]  /= A[k][k]              for i > k
 *        A[i][j]  -= A[i][k] * A[k][j]    for i,j > k
 *     else if info == 0: info = k+1
 *
 * Register use:
 *   rdi = n, rsi = A base, rdx = ipiv base
 *   rbp = row stride in bytes (8*n)
 *   rbx = k,  r12 = &A[k*n] (current row base),  r15 = info
 *
 * x86-64 System V, GNU as, AT&T syntax.  SSE2/AVX/AVX2 only.
 */

    .text
    .globl  lu
    .type   lu, @function

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r15

    movq    %rdi, %rbp
    shlq    $3, %rbp                /* rbp = 8*n = row stride (bytes) */
    xorl    %ebx, %ebx              /* k = 0 */
    movq    %rsi, %r12              /* r12 = &A[k][0] */
    xorl    %r15d, %r15d            /* info = 0 */
    vmovdqa .Labsmask(%rip), %xmm8  /* 0x7fff.. for |x| */

/* ============================ step k ============================ */
.Lk_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    /* ---- pivot search: first i >= k with max |A[i][k]| ---- */
    leaq    (%r12,%rbx,8), %r9      /* r9 = &A[k][k] */
    vmovsd  (%r9), %xmm0
    vandpd  %xmm8, %xmm0, %xmm0     /* max = |A[k][k]| */
    movq    %rbx, %r8               /* jp = k */
    leaq    1(%rbx), %rax           /* i = k+1 */
    addq    %rbp, %r9               /* r9 = &A[k+1][k] */
.Lpiv_loop:
    cmpq    %rdi, %rax
    jge     .Lpiv_done
    vmovsd  (%r9), %xmm1
    vandpd  %xmm8, %xmm1, %xmm1     /* cand = |A[i][k]| */
    vcomisd %xmm0, %xmm1            /* cand > max ? */
    jbe     .Lpiv_next              /* keep first (smallest i) on ties */
    vmovapd %xmm1, %xmm0            /* AVX reg->reg copy (only low qword used) */
    movq    %rax, %r8
.Lpiv_next:
    incq    %rax
    addq    %rbp, %r9
    jmp     .Lpiv_loop
.Lpiv_done:
    movq    %r8, (%rdx,%rbx,8)      /* ipiv[k] = jp */

    /* r10 = &A[jp][0], xmm5 = pivot value A[jp][k] */
    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%rsi,%rax), %r10
    vmovsd  (%r10,%rbx,8), %xmm5

    vxorpd  %xmm7, %xmm7, %xmm7
    vucomisd %xmm7, %xmm5           /* pivot vs 0.0 */
    jne     .Lpiv_ok
    jp      .Lpiv_ok                /* NaN behaves as .NE. 0 */
    /* zero pivot: column below is all zero -> nothing to swap/scale */
    testq   %r15, %r15
    jnz     .Lnext_k
    leaq    1(%rbx), %r15           /* info = k+1 (first zero pivot) */
    jmp     .Lnext_k

.Lpiv_ok:
    /* ---- interchange rows k and jp, all n columns ---- */
    cmpq    %rbx, %r8
    je      .Lswap_done
    movq    %rdi, %rcx              /* count = n */
    movq    %r12, %r9               /* row k */
    movq    %r10, %r11              /* row jp */
.Lswap4:
    cmpq    $4, %rcx
    jb      .Lswap1
    vmovupd (%r9), %ymm0
    vmovupd (%r11), %ymm1
    vmovupd %ymm1, (%r9)
    vmovupd %ymm0, (%r11)
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lswap4
.Lswap1:
    testq   %rcx, %rcx
    jz      .Lswap_done
    vmovsd  (%r9), %xmm0
    vmovsd  (%r11), %xmm1
    vmovsd  %xmm1, (%r9)
    vmovsd  %xmm0, (%r11)
    addq    $8, %r9
    addq    $8, %r11
    decq    %rcx
    jmp     .Lswap1
.Lswap_done:

    movq    %rdi, %rcx
    subq    %rbx, %rcx
    decq    %rcx                    /* count = n-k-1 */
    jz      .Lnext_k                /* k == n-1: nothing below/right */

    /* ---- divide column below the diagonal by the pivot ---- */
    leaq    (%r12,%rbx,8), %r9
    addq    %rbp, %r9               /* r9 = &A[k+1][k] */
.Lscale_loop:
    vmovsd  (%r9), %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0     /* A[i][k] /= piv */
    vmovsd  %xmm0, (%r9)
    addq    %rbp, %r9
    decq    %rcx
    jnz     .Lscale_loop

    /* ---- rank-1 update of trailing submatrix ---- */
    movq    %rdi, %rcx
    subq    %rbx, %rcx
    decq    %rcx                    /* rows = n-k-1 (>= 1 here) */
    leaq    (%r12,%rbp), %r9        /* r9 = &A[k+1][0] */
    leaq    8(%r12,%rbx,8), %r11    /* r11 = &A[k][k+1] (const row ptr) */
.Lrow_loop:
    vbroadcastsd (%r9,%rbx,8), %ymm4   /* lik = A[i][k] */
    movq    %rdi, %rax
    subq    %rbx, %rax
    decq    %rax                    /* cols = n-k-1 */
    leaq    8(%r9,%rbx,8), %r8      /* r8 = &A[i][k+1] */
    movq    %r11, %r10              /* r10 = &A[k][k+1] */
.Lcol4:
    cmpq    $4, %rax
    jb      .Lcol1
    vmovupd (%r10), %ymm0
    vmovupd (%r8), %ymm1
    vmulpd  %ymm4, %ymm0, %ymm0     /* lik * A[k][j] */
    vsubpd  %ymm0, %ymm1, %ymm1     /* A[i][j] - ... */
    vmovupd %ymm1, (%r8)
    addq    $32, %r8
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lcol4
.Lcol1:
    testq   %rax, %rax
    jz      .Lrow_next
    vmovsd  (%r10), %xmm0
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm4, %xmm0, %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8
    addq    $8, %r10
    decq    %rax
    jmp     .Lcol1
.Lrow_next:
    addq    %rbp, %r9
    decq    %rcx
    jnz     .Lrow_loop

.Lnext_k:
    addq    %rbp, %r12              /* advance row base to row k+1 */
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %r15, %rax              /* return info */
    vzeroupper
    popq    %r15
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
