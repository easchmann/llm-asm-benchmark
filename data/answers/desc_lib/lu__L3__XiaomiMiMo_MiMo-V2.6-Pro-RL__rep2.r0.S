/*
 * long lu(long n, double *A, long *ipiv);
 *
 *   %rdi = n      (n >= 1)
 *   %rsi = A      (n*n doubles, row-major, input / output)
 *   %rdx = ipiv   (n longs, output only)
 *
 * In-place LU factorisation with partial pivoting.
 * Returns 0, or k+1 for the first column k whose largest |entry| is 0.
 *
 * Register use:
 *   r12 = n               r13 = A               r14 = ipiv
 *   r15 = &A[k][0]        r11 = 8*n (stride)    rbx = k
 *   rbp = return value    xmm15 = sign-clear mask
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n                    */
        movq    %rsi, %r13              /* r13 = A                    */
        movq    %rdx, %r14              /* r14 = ipiv                 */

        movabs  $0x7fffffffffffffff, %rax
        movq    %rax, %xmm15            /* |x| mask                   */

        xorl    %ebx, %ebx              /* rbx = k = 0                */
        xorq    %rbp, %rbp              /* rbp = retval = 0           */
        movq    %r13, %r15              /* r15 = &row k               */
        movq    %r12, %r11
        shlq    $3, %r11                /* r11 = 8*n                  */

/* ============================ column loop ============================ */
.Lcol:
        cmpq    %r12, %rbx
        jge     .Lret

        /* ---------- 1. partial pivot search in column k ---------- */
        movq    %rbx, %r8               /* r8 = p = k                 */
        movsd   (%r15,%rbx,8), %xmm0    /* max |entry|                */
        andpd   %xmm15, %xmm0

        movq    %r12, %rcx
        subq    %rbx, %rcx
        decq    %rcx                    /* rcx = n-k-1 rows to scan   */
        jz      .Lsearch_done

        leaq    1(%rbx), %rdx           /* rdx = i = k+1              */
        leaq    (%r15,%rbx,8), %rsi
        addq    %r11, %rsi              /* rsi = &A[i][k]             */
.Lsearch:
        movsd   (%rsi), %xmm1
        andpd   %xmm15, %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lsearch_next           /* keep first maximum         */
        movapd  %xmm1, %xmm0
        movq    %rdx, %r8               /* p = i                      */
.Lsearch_next:
        addq    %r11, %rsi
        incq    %rdx
        decq    %rcx
        jnz     .Lsearch

.Lsearch_done:
        movq    %r8, (%r14,%rbx,8)      /* ipiv[k] = p                */
        movq    %xmm0, %rdi
        testq   %rdi, %rdi
        jz      .Lzero_pivot            /* no pivot: skip swap/divide */

        /* ---------- 2. swap rows k and p over the full length ---------- */
        cmpq    %rbx, %r8
        je      .Lswapped
        imulq   %r12, %r8
        shlq    $3, %r8
        addq    %r13, %r8               /* r8 = &row p                */

        movq    %r15, %rsi
        movq    %r8, %rdi
        movq    %r12, %rcx
        shrq    $2, %rcx                /* n/4 vector chunks          */
        jz      .Lswap_tail
.Lswap_vec:
        vmovupd (%rsi), %ymm0
        vmovupd (%rdi), %ymm1
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lswap_vec
.Lswap_tail:
        movq    %r12, %rcx
        andq    $3, %rcx
        jz      .Lswapped
.Lswap_scalar:
        movsd   (%rsi), %xmm0
        movsd   (%rdi), %xmm1
        movsd   %xmm1, (%rsi)
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lswap_scalar
.Lswapped:

        /* ---------- 3. divide column k and update the trailing part ---------- */
        movsd   (%r15,%rbx,8), %xmm7    /* pivot = A[k][k]            */

        movq    %r12, %r8
        subq    %rbx, %r8
        decq    %r8                     /* r8 = n-k-1 columns         */

        movq    %r12, %rcx
        subq    %rbx, %rcx
        decq    %rcx                    /* rcx = n-k-1 rows           */
        jz      .Lnext

        leaq    (%r15,%r11), %r9        /* r9 = &row k+1              */
.Lrow:
        leaq    (%r9,%rbx,8), %rsi      /* rsi = &A[i][k]             */
        movsd   (%rsi), %xmm1           /* m = A[i][k] / pivot        */
        divsd   %xmm7, %xmm1
        movsd   %xmm1, (%rsi)           /* store the multiplier       */
        vbroadcastsd (%rsi), %ymm1      /* broadcast m                */

        leaq    8(%r9,%rbx,8), %rdi     /* rdi = &A[i][k+1]           */
        leaq    8(%r15,%rbx,8), %r10    /* r10 = &A[k][k+1]           */
        movq    %r8, %rdx               /* rdx = n-k-1 columns        */

        cmpq    $4, %rdx
        jb      .Lupd_tail
.Lupd_vec:
        vmovupd (%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2     /* m * A[k][j]                */
        vmovupd (%rdi), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3     /* A[i][j] - m * A[k][j]      */
        vmovupd %ymm3, (%rdi)
        addq    $32, %r10
        addq    $32, %rdi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lupd_vec
.Lupd_tail:
        testq   %rdx, %rdx
        jz      .Lrow_next
.Lupd_scalar:
        movsd   (%r10), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   (%rdi), %xmm3
        subsd   %xmm2, %xmm3
        movsd   %xmm3, (%rdi)
        addq    $8, %r10
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lupd_scalar
.Lrow_next:
        addq    %r11, %r9
        decq    %rcx
        jnz     .Lrow
        jmp     .Lnext

        /* ---------- zero pivot column: record k+1 once, move on ---------- */
.Lzero_pivot:
        testq   %rbp, %rbp
        jnz     .Lnext
        leaq    1(%rbx), %rbp

.Lnext:
        addq    %r11, %r15              /* next row base              */
        incq    %rbx
        jmp     .Lcol

.Lret:
        movq    %rbp, %rax
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu
