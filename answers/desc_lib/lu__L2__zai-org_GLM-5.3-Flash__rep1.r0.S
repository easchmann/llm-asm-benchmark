/*  long lu(long n, double *A, long *ipiv)

    LU factorization with partial pivoting:  P A = L U.

    A is n x n, row-major: A[i*n + j].  On return:
        A[i][j] = L[i][j]  (i > j),   A[i][j] = U[i][j]  (i <= j)
    ipiv[k] = pivot row index for step k (smallest row attaining the
    column maximum, searched before the swap of step k).

    Returns: k+1 for the first step k whose pivot is 0, or 0 if none.

    AT&T syntax, System V AMD64, GNU as.  Uses SSE2/AVX/AVX2 only.
    Plain vfmul+vsub (no FMA contraction) so every result is rounded
    exactly like the scalar C reference (div / mul / sub, IEEE double). */

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = n, rsi = A, rdx = ipiv  (held for the whole routine) */
    movq    %rdi, %r11
    shlq    $3, %r11             /* r11 = n*8 : row stride in bytes        */
    movabs  $-1, %r15            /* r15 = index of first zero-pivot, -1=none*/
    xorl    %r14d, %r14d         /* r14 = k                                 */

    /* |x| mask for doubles -> xmm13/ymm13 */
    movabs  $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm13
    vbroadcastsd %xmm13, %ymm13

.Lkloop:
    /* rbx = &A[k][k] = A + k*n*8 + k*8 */
    movq    %r14, %rax
    imulq   %r11, %rax
    leaq    (%rsi,%rax), %rbx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rbx

    /* -------- pivot search over rows k..n-1 of column k --------
       single pass: strict '>' update keeps the SMALLEST index of
       the maximum; if the column is all zero, p stays k.          */
    movq    %rdi, %rcx
    subq    %r14, %rcx           /* count = n - k */
    movq    %rbx, %r12           /* running &A[i][k] */
    movq    %r14, %r10           /* i = k */
    movq    %r14, %r13           /* p = k */
    vxorpd  %xmm1, %xmm1, %xmm1  /* m = 0.0 */
    .p2align 4
.Lsearch:
    vmovsd  (%r12), %xmm0
    vandpd  %xmm13, %xmm0, %xmm0 /* a = |x| */
    vucomisd %xmm1, %xmm0        /* compare a with m */
    jbe     1f
    vmovapd %xmm0, %xmm1         /* m = a */
    movq    %r10, %r13           /* p = i */
1:  addq    %r11, %r12
    incq    %r10
    decq    %rcx
    jnz     .Lsearch

    /* -------- zero pivot column? (m == 0 <=> whole column zero) -------- */
    vpxor   %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1        /* compare m with 0 */
    je      .Lzeropiv

    /* -------- ipiv[k] = p -------- */
    movq    %r13, (%rdx,%r14,8)

    /* -------- swap rows k and p (all n columns) -------- */
    cmpq    %r14, %r13
    je      .Lnoswap
    movq    %r14, %rax
    imulq   %r11, %rax
    leaq    (%rsi,%rax), %r8     /* row k */
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%rsi,%rax), %r9     /* row p */
    movq    %rdi, %rcx
    .p2align 4
.LswapV:
    cmpq    $4, %rcx
    jb      .LswapT
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .LswapV
.LswapT:
    testq   %rcx, %rcx
    jz      .Lswapdone
    vmovsd  (%r8), %xmm0
    vmovsd  (%r9), %xmm1
    vmovsd  %xmm1, (%r8)
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .LswapT
.Lswapdone:
.Lnoswap:

    /* -------- elimination of rows k+1 .. n-1 --------
       cnt = n-k-1 rows below AND cnt columns right of the pivot,
       so one counting constant serves both loops.  Per row i:
         f = A[i][k] / pivot  (stored as L[i][k])
         A[i][k+1..n-1] -= f * A[k][k+1..n-1]
       (vectorized over the contiguous tail of the row)          */
    movq    %rdi, %r13
    subq    %r14, %r13
    decq    %r13                 /* cnt = n - k - 1 */
    jz      .Ladvance

    vmovsd  (%rbx), %xmm2        /* pivot = A[k][k] (after swap) */
    leaq    8(%rbx), %r8         /* &A[k][k+1]  : U row (fixed)  */
    leaq    (%rbx,%r11), %r9     /* &A[k+1][k]                    */
    movq    %r13, %rbx           /* rows remaining                */
    movq    %r13, %r12
    shlq    $2, %r12             /* full 4-double blocks          */
    andq    $3, %r13             /* scalar tail count             */
    .p2align 4
.Lrow:
    vmovsd  (%r9), %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3  /* f = A[i][k] / pivot           */
    vmovsd  %xmm3, (%r9)         /* store L[i][k]                 */
    vbroadcastsd %xmm3, %ymm4
    leaq    8(%r9), %rax         /* &A[i][k+1]                    */
    movq    %r8, %r10            /* cursor into U row             */
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Ltail
.Lvec:
    vmovupd (%r10), %ymm0        /* U chunk                       */
    vmulpd  %ymm4, %ymm0, %ymm0  /* f * U                         */
    vmovupd (%rax), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1  /* A - f*U                       */
    vmovupd %ymm1, (%rax)
    addq    $32, %r10
    addq    $32, %rax
    decq    %rcx
    jnz     .Lvec
.Ltail:
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .Lrowdone
.LtailL:
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %r10
    addq    $8, %rax
    decq    %rcx
    jnz     .LtailL
.Lrowdone:
    addq    %r11, %r9            /* next row i                    */
    decq    %rbx
    jnz     .Lrow

.Ladvance:
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lkloop
    jmp     .Ldone

.Lzeropiv:
    /* column k is entirely zero below (and at) the diagonal:
       ipiv[k] = k, no real swap, nothing to divide/eliminate   */
    movq    %r14, (%rdx,%r14,8)  /* ipiv[k] = k                   */
    cmpq    $-1, %r15
    jne     .Ladvance
    movq    %r14, %r15           /* remember first such k         */
    jmp     .Ladvance

.Ldone:
    vzeroupper
    cmpq    $-1, %r15
    jne     5f
    xorl    %eax, %eax           /* no zero pivot -> 0            */
    jmp     6f
5:  leaq    1(%r15), %rax        /* return k + 1                  */
6:  popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
