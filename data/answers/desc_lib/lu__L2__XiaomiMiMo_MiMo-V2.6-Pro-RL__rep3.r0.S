/*
 *  long lu(long n, double *A, long *ipiv);
 *
 *  In-place LU factorisation with partial pivoting:   P * A = L * U
 *
 *    - L unit lower triangular (strictly lower part kept in A),
 *    - U upper triangular       (kept in A),
 *    - P = row interchanges k <-> ipiv[k] applied for k = 0 .. n-1 in that order
 *      (each interchange is applied to whole rows, i.e. to all n columns,
 *       exactly as LAPACK's dgetrf/dlaswp does, so that P*A = L*U holds).
 *
 *  ipiv[k] is the smallest row index i >= k with
 *  |A^(k)_ik| = max_{i' >= k} |A^(k)_i'k|
 *
 *  If the pivot is zero the step performs no interchange, no division and
 *  no trailing update (the multiplier column is already all zero), and the
 *  1-based index of the first such column is returned; 0 otherwise.
 *
 *  x86-64, System V ABI, GNU assembler, AT&T syntax.
 *  Only SSE2/AVX/AVX2 instructions are used (no AVX-512, no calls).
 */

        .text
        .p2align 4
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                      */
        movq    %rsi, %r14              /* r14 = A                      */
        movq    %rdx, %r13              /* r13 = ipiv                   */
        xorl    %ebx, %ebx              /* rbx = result (0 = none)      */
        leaq    0(,%rdi,8), %r9         /* r9  = 8*n  (row stride)      */
        movq    %rsi, %r8               /* r8  = &A[k][k]               */
        xorq    %r12, %r12              /* r12 = k = 0                  */
        vmovupd .Labs(%rip), %xmm4      /* mask for |x|                 */
        vxorpd  %xmm5, %xmm5, %xmm5     /* 0.0                          */

/* =====================  main column loop  ===================== */
.Lk_loop:
        /* --- 1) find the pivot row: p = argmax |A[i][k]|, i >= k --- */
        vmovsd  (%r8), %xmm1
        vandpd  %xmm4, %xmm1, %xmm1     /* max = |A[k][k]|              */
        movq    %r12, %r10              /* p = k                        */
        movq    %r8,  %rdx              /* cursor = &A[i][k]            */
        movq    %r12, %r11              /* i = k                        */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                    /* rcx = n-k-1                  */
        jz      .Lsearch_done
.Lsearch_loop:
        addq    %r9, %rdx
        incq    %r11
        vmovsd  (%rdx), %xmm2
        vandpd  %xmm4, %xmm2, %xmm2
        vcomisd %xmm1, %xmm2            /* |A[i][k]| ? max              */
        jbe     .Lsearch_next           /* strict '>'  -> smallest idx  */
        vmovapd %xmm2, %xmm1
        movq    %r11, %r10
.Lsearch_next:
        decq    %rcx
        jnz     .Lsearch_loop
.Lsearch_done:
        movq    %r10, (%r13,%r12,8)     /* ipiv[k] = p                  */

        /* --- 2) zero pivot? --- */
        vcomisd %xmm5, %xmm1
        jne     .Lpivot_ok
.Lzero_pivot:
        testq   %rbx, %rbx              /* first zero pivot already?    */
        jne     .Lnext_k
        leaq    1(%r12), %rbx           /* result = k+1                 */
        jmp     .Lnext_k

.Lpivot_ok:
        /* --- 3) interchange rows k and p (all n columns) --- */
        cmpq    %r10, %r12
        je      .Lswapped
        imulq   %r9, %r12, %rdi
        addq    %r14, %rdi              /* rdi = &A[k][0]               */
        imulq   %r9, %r10, %rsi
        addq    %r14, %rsi              /* rsi = &A[p][0]               */
        movq    %r15, %rcx
        shrq    $2, %rcx
        jz      .Lswap_tail
.Lswap_vec:
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm0, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lswap_vec
.Lswap_tail:
        movq    %r15, %rcx
        andq    $3, %rcx
        jz      .Lswapped
.Lswap_sca:
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmovsd  %xmm1, (%rdi)
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lswap_sca
.Lswapped:

        /* --- 4) multipliers:  A[i][k] /= A[k][k]  (i > k) --- */
        vmovsd  (%r8), %xmm3            /* pivot = A[k][k]              */
        movq    %r8, %rdi
        addq    %r9, %rdi               /* &A[k+1][k]                   */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx
        jz      .Lupdate
.Ldiv_loop:
        vmovsd  (%rdi), %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0     /* round correctly, like C "/"  */
        vmovsd  %xmm0, (%rdi)
        addq    %r9, %rdi
        decq    %rcx
        jnz     .Ldiv_loop

        /* --- 5) A[i][j] -= A[i][k]*A[k][j],  i,j > k --- */
.Lupdate:
        movq    %r15, %r11
        subq    %r12, %r11
        decq    %r11                    /* r11 = n-k-1  (rows)          */
        jz      .Lnext_k
        movq    %r11, %rdx
        shrq    $2, %rdx                /* 4-wide chunks per row        */
        movq    %r11, %rax
        andq    $3, %rax                /* tail elements per row        */
        movq    %r8, %rsi
        addq    %r9, %rsi               /* rsi = &A[k+1][k]             */
.Lrow_loop:
        vbroadcastsd (%rsi), %ymm2      /* ymm2 = A[i][k]               */
        leaq    8(%rsi), %rdi           /* &A[i][k+1]                   */
        leaq    8(%r8), %r10            /* &A[k][k+1]                   */
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      .Lupd_sca
.Lupd_vec:
        vmovupd (%rdi), %ymm0
        vmulpd  (%r10), %ymm2, %ymm1    /* l * U[j..]                   */
        vsubpd  %ymm1, %ymm0, %ymm0     /* A - l*U   (>= SSE2 rounding) */
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        decq    %rcx
        jnz     .Lupd_vec
.Lupd_sca:
        movq    %rax, %rcx
        testq   %rcx, %rcx
        jz      .Lrow_next
.Lupd_sca_loop:
        vmovsd  (%rdi), %xmm0
        vmulsd  (%r10), %xmm2, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lupd_sca_loop
.Lrow_next:
        addq    %r9, %rsi
        decq    %r11
        jnz     .Lrow_loop

        /* --- next column: advance &A[k][k] and k --- */
.Lnext_k:
        leaq    8(%r8,%r9), %r8
        incq    %r12
        cmpq    %r15, %r12
        jb      .Lk_loop

        movq    %rbx, %rax              /* return value                 */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
