/*
 *  long lu(long n, double *A, long *ipiv);
 *
 *  In-place LU factorisation with partial pivoting for a row-major
 *  n x n matrix A (element (i,j) is A[i*n + j]).
 *
 *  Below the diagonal the multipliers L are stored (the unit diagonal of L
 *  is not stored); on and above the diagonal U is stored.  ipiv[k] receives
 *  the index of the pivot row used for column k (0-based).
 *
 *  Returns 0, or (K+1) where K is the first column whose largest entry in
 *  absolute value is zero (the pivot search and ipiv write still happen,
 *  but no swap / division / update is done for that column).
 *
 *  System V AMD64:  n -> %rdi,  A -> %rsi,  ipiv -> %rdx,  result -> %rax.
 *
 *  Register use in the column loop:
 *    %rdi   n
 *    %rdx   running pointer into ipiv
 *    %rcx   k
 *    %r8    &A[k][0]   (first element of row k)
 *    %r9    &A[k][k]   (pivot element)
 *    %r12   0, or (K+1) for the first zero column K
 *    %r10,%r11,%rax,%rsi,%rbx scratch (rbx is saved/restored)
 *    %xmm15 abs mask, %xmm2 pivot, %ymm3 broadcast quotient
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %r12
        pushq   %rbx
        xorl    %r12d, %r12d               /* no zero pivot seen yet    */

        testq   %rdi, %rdi
        jle     .Lreturn                   /* n <= 0: nothing to do     */

        movq    %rsi, %r8                  /* r8 = &A[k][0]             */
        movq    %rsi, %r9                  /* r9 = &A[k][k]             */
        xorl    %ecx, %ecx                 /* k = 0                     */

        movabsq $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm15               /* mask: clear sign bit      */

        .p2align 4
.Lk_loop:
        /* ---------- 1. partial pivot search in column k ---------- */
        movq    %rcx, %rax                 /* p = k                     */
        vmovsd  (%r9), %xmm1
        vandpd  %xmm15, %xmm1, %xmm1       /* curmax = |A[k][k]|        */
        movq    %rdi, %r11
        subq    %rcx, %r11                 /* n - k                     */
        cmpq    $1, %r11
        jbe     .Lsearch_done              /* only row k is a candidate */
        leaq    (%r9,%rdi,8), %r10         /* ptr = &A[k+1][k]          */
        leaq    1(%rcx), %r11              /* i = k+1                   */
.Lsearch_loop:
        vmovsd  (%r10), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0       /* |A[i][k]|                 */
        vucomisd %xmm1, %xmm0              /* val ? curmax              */
        jbe     .Lsearch_next              /* strict > keeps the first  */
        vmovapd %xmm0, %xmm1
        movq    %r11, %rax                 /* p = i                     */
.Lsearch_next:
        leaq    (%r10,%rdi,8), %r10        /* ptr += n*8                */
        incq    %r11
        cmpq    %rdi, %r11
        jb      .Lsearch_loop
.Lsearch_done:
        movq    %rax, (%rdx)               /* ipiv[k] = p               */
        addq    $8, %rdx

        /* ---------- 2. zero pivot? ---------- */
        vmovq   %xmm1, %r10
        testq   %r10, %r10
        jnz     .Lpivot_ok
        testq   %r12, %r12                 /* remember first zero col   */
        jnz     .Ladvance
        leaq    1(%rcx), %r12
        jmp     .Ladvance
.Lpivot_ok:

        /* ---------- 3. swap rows k and p (whole rows) ---------- */
        cmpq    %rcx, %rax
        je      .Lnoswap
        movq    %rax, %r10
        subq    %rcx, %r10                 /* p - k                     */
        imulq   %rdi, %r10                 /* (p-k)*n                   */
        leaq    (%r8,%r10,8), %r10         /* r10 = &A[p][0]            */
        movq    %rdi, %rsi                 /* n elements                */
        movq    %r8, %rax                  /* rax = &A[k][0]            */
.Lswap_vec:
        cmpq    $4, %rsi
        jb      .Lswap_tail
        vmovupd (%rax), %ymm0
        vmovupd (%r10), %ymm1
        vmovupd %ymm1, (%rax)
        vmovupd %ymm0, (%r10)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %rsi
        jmp     .Lswap_vec
.Lswap_tail:
        testq   %rsi, %rsi
        jz      .Lnoswap
.Lswap_s:
        vmovsd  (%rax), %xmm0
        vmovsd  (%r10), %xmm1
        vmovsd  %xmm1, (%rax)
        vmovsd  %xmm0, (%r10)
        addq    $8, %rax
        addq    $8, %r10
        decq    %rsi
        jnz     .Lswap_s
.Lnoswap:

        /* ---------- 4. division + rank-1 update ---------- */
        vmovsd  (%r9), %xmm2               /* pivot = A[k][k]           */
        movq    %rdi, %rsi
        subq    %rcx, %rsi
        decq    %rsi                       /* number of rows below k    */
        jle     .Ladvance
        leaq    (%r9,%rdi,8), %r10         /* r10 = &A[k+1][k]          */

        .p2align 4
.Lrow_loop:
        vmovsd  (%r10), %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0        /* q = A[i][k] / A[k][k]     */
        vmovsd  %xmm0, (%r10)              /* store multiplier          */
        vbroadcastsd %xmm0, %ymm3

        movq    %rdi, %r11
        subq    %rcx, %r11
        decq    %r11                       /* columns k+1 .. n-1        */
        leaq    8(%r9), %rax               /* rax = &A[k][k+1]          */
        leaq    8(%r10), %rbx              /* rbx = &A[i][k+1]          */
.Lcol_loop:
        cmpq    $8, %r11
        jb      .Lcol_lt8
        vmovupd (%rax), %ymm0
        vmovupd 32(%rax), %ymm1
        vmovupd (%rbx), %ymm4
        vmovupd 32(%rbx), %ymm5
        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vsubpd  %ymm0, %ymm4, %ymm4
        vsubpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm4, (%rbx)
        vmovupd %ymm5, 32(%rbx)
        addq    $64, %rax
        addq    $64, %rbx
        subq    $8, %r11
        jmp     .Lcol_loop
.Lcol_lt8:
        cmpq    $4, %r11
        jb      .Lcol_lt4
        vmovupd (%rax), %ymm0
        vmovupd (%rbx), %ymm4
        vmulpd  %ymm3, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%rbx)
        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %r11
.Lcol_lt4:
        testq   %r11, %r11
        jz      .Lrow_next
.Lcol_s:
        vmovsd  (%rax), %xmm0
        vmovsd  (%rbx), %xmm4
        vmulsd  %xmm3, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rbx)
        addq    $8, %rax
        addq    $8, %rbx
        decq    %r11
        jnz     .Lcol_s
.Lrow_next:
        leaq    (%r10,%rdi,8), %r10        /* next row below k          */
        decq    %rsi
        jnz     .Lrow_loop

        /* ---------- 5. next column ---------- */
.Ladvance:
        leaq    (%r8,%rdi,8), %r8          /* &A[k+1][0]                */
        leaq    8(%r9,%rdi,8), %r9         /* &A[k+1][k+1]              */
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lk_loop

.Lreturn:
        movq    %r12, %rax
        vzeroupper
        popq    %rbx
        popq    %r12
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
