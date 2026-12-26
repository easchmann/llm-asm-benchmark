/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorization with partial (row) pivoting, row-major storage.
 *
 * System V AMD64:  rdi = n , rsi = A , rdx = ipiv , return value in rax
 *
 * No calls, no libraries.  Uses AVX (subset of AVX2 class) instructions.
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

        movq    %rdi, %r15              /* r15 = n                    */
        movq    %rsi, %r14              /* r14 = A (base)             */
        movq    %rdx, %r13              /* r13 = ipiv (base)          */
        xorl    %r8d, %r8d              /* r8  = info = 0             */
        movq    %r15, %r9
        shlq    $3, %r9                 /* r9  = 8*n  (row stride)    */
        movabsq $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm7
        vmovddup %xmm7, %xmm7           /* xmm7 = fabs() mask         */

        xorq    %r12, %r12              /* r12 = k = 0                */
        movq    %r14, %r10              /* r10 = &A[k][0]             */

/* ------------------------------------------------------------------ */
/* for (k = 0; k < n; k++)                                              */
/* ------------------------------------------------------------------ */
.Lk_loop:
        cmpq    %r15, %r12
        jge     .Lk_done

        leaq    (%r10,%r12,8), %rbx     /* rbx = &A[k][k]             */
        movq    %r12, %rdx              /* rdx = p = k                */
        movq    %rbx, %r11              /* r11 = &A[p][k]             */
        vmovsd  (%rbx), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* curmax = |A[k][k]|         */

        leaq    1(%r12), %rcx           /* i = k+1                    */
        leaq    (%rbx,%r9), %rax        /* ptr = &A[i][k]             */
.Lpivot_loop:
        cmpq    %r15, %rcx
        jge     .Lpivot_end
        vmovsd  (%rax), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1     /* |A[i][k]|                  */
        vucomisd %xmm0, %xmm1
        ja      .Lpivot_better          /* strict '>'  -> first max   */
.Lpivot_next:
        addq    %r9, %rax
        incq    %rcx
        jmp     .Lpivot_loop
.Lpivot_better:
        movq    %rcx, %rdx              /* p = i                      */
        movq    %rax, %r11              /* &A[p][k]                   */
        vmovapd %xmm1, %xmm0            /* curmax = |A[i][k]|         */
        jmp     .Lpivot_next
.Lpivot_end:
        movq    %rdx, (%r13,%r12,8)     /* ipiv[k] = p                */

        vmovsd  (%r11), %xmm1           /* xmm1 = A[p][k]             */
        vxorpd  %xmm2, %xmm2, %xmm2
        vucomisd %xmm2, %xmm1
        jp      .Lnonzero               /* NaN counts as != 0.0       */
        jz      .Lzero                  /* exactly 0.0                */

/* ------------------------------------------------------------------ */
/* A[p][k] != 0 :  swap rows k and p (if needed), then scale the column */
/* ------------------------------------------------------------------ */
.Lnonzero:
        cmpq    %r12, %rdx
        je      .Lno_swap
        movq    %r12, %rcx
        shlq    $3, %rcx                /* 8*k                        */
        movq    %r11, %rsi
        subq    %rcx, %rsi              /* rsi = &A[p][0]             */
        movq    %r10, %rdi              /* rdi = &A[k][0]             */
        movq    %r15, %rcx              /* count = n                  */
.Lswap_loop:
        cmpq    $8, %rcx
        jb      .Lswap4
        vmovupd   (%rdi), %ymm0
        vmovupd   (%rsi), %ymm1
        vmovupd  32(%rdi), %ymm2
        vmovupd  32(%rsi), %ymm3
        vmovupd   %ymm1, (%rdi)
        vmovupd   %ymm0, (%rsi)
        vmovupd   %ymm3, 32(%rdi)
        vmovupd   %ymm2, 32(%rsi)
        addq    $64, %rdi
        addq    $64, %rsi
        subq    $8, %rcx
        jmp     .Lswap_loop
.Lswap4:
        cmpq    $4, %rcx
        jb      .Lswap_tail
        vmovupd   (%rdi), %ymm0
        vmovupd   (%rsi), %ymm1
        vmovupd   %ymm1, (%rdi)
        vmovupd   %ymm0, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
.Lswap_tail:
        testq   %rcx, %rcx
        jz      .Lno_swap
        vmovsd    (%rdi), %xmm0
        vmovsd    (%rsi), %xmm1
        vmovsd    %xmm1, (%rdi)
        vmovsd    %xmm0, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jmp     .Lswap_tail

/* A[i][k] /= A[k][k]  for i = k+1 .. n-1   (scalar, matches C '/' exactly) */
.Lno_swap:
        vmovsd  (%rbx), %xmm3           /* A[k][k] after the swap     */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                    /* n - k - 1                  */
        leaq    (%rbx,%r9), %rax        /* &A[k+1][k]                 */
.Ldiv_loop:
        testq   %rcx, %rcx
        jle     .Lupdate
        vmovsd  (%rax), %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0     /* A[i][k] / A[k][k]          */
        vmovsd  %xmm0, (%rax)
        addq    %r9, %rax
        decq    %rcx
        jmp     .Ldiv_loop

/* ------------------------------------------------------------------ */
/* A[p][k] == 0 :  only record the first zero pivot in info             */
/* ------------------------------------------------------------------ */
.Lzero:
        testq   %r8, %r8
        jnz     .Lupdate
        leaq    1(%r12), %r8            /* info = k + 1               */

/* ------------------------------------------------------------------ */
/* trailing update:  A[i][j] -= A[i][k] * A[k][j]                       */
/*   i = k+1..n-1 , j = k+1..n-1                                        */
/* ------------------------------------------------------------------ */
.Lupdate:
        movq    %r15, %rax
        subq    %r12, %rax
        decq    %rax                    /* ncols = n - k - 1          */
        jle     .Lnext_k
        leaq    1(%r12), %rcx           /* i = k+1                    */
        leaq    (%rbx,%r9), %rdi        /* &A[i][k]                   */
.Lupd_i:
        cmpq    %r15, %rcx
        jge     .Lnext_k
        vbroadcastsd (%rdi), %ymm0      /* factor = A[i][k] (4x)      */
        movq    %rax, %rsi              /* remaining columns          */
        leaq    8(%rdi), %r11           /* &A[i][k+1]                 */
        leaq    8(%rbx), %rdx           /* &A[k][k+1]                 */

.Lupd_j:
        cmpq    $8, %rsi
        jb      .Lupd_j4
        vmovupd   (%rdx), %ymm1
        vmovupd  32(%rdx), %ymm3
        vmulpd    %ymm0, %ymm1, %ymm1
        vmulpd    %ymm0, %ymm3, %ymm3
        vmovupd   (%r11), %ymm2
        vmovupd  32(%r11), %ymm4
        vsubpd    %ymm1, %ymm2, %ymm2
        vsubpd    %ymm3, %ymm4, %ymm4
        vmovupd   %ymm2, (%r11)
        vmovupd   %ymm4, 32(%r11)
        addq    $64, %r11
        addq    $64, %rdx
        subq    $8, %rsi
        jmp     .Lupd_j

.Lupd_j4:
        cmpq    $4, %rsi
        jb      .Lupd_j2
        vmovupd   (%rdx), %ymm1
        vmulpd    %ymm0, %ymm1, %ymm1
        vmovupd   (%r11), %ymm2
        vsubpd    %ymm1, %ymm2, %ymm2
        vmovupd   %ymm2, (%r11)
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %rsi

.Lupd_j2:
        cmpq    $2, %rsi
        jb      .Lupd_j1
        vmovupd   (%rdx), %xmm1
        vmulpd    %xmm0, %xmm1, %xmm1
        vmovupd   (%r11), %xmm2
        vsubpd    %xmm1, %xmm2, %xmm2
        vmovupd   %xmm2, (%r11)
        addq    $16, %r11
        addq    $16, %rdx
        subq    $2, %rsi

.Lupd_j1:
        testq   %rsi, %rsi
        jz      .Lupd_next_i
        vmovsd    (%rdx), %xmm1
        vmulsd    %xmm0, %xmm1, %xmm1
        vmovsd    (%r11), %xmm2
        vsubsd    %xmm1, %xmm2, %xmm2
        vmovsd    %xmm2, (%r11)

.Lupd_next_i:
        addq    %r9, %rdi               /* next row's &A[i][k]        */
        incq    %rcx
        jmp     .Lupd_i

/* ------------------------------------------------------------------ */
.Lnext_k:
        addq    %r9, %r10               /* row k -> row k+1           */
        incq    %r12
        jmp     .Lk_loop

.Lk_done:
        vzeroupper
        movq    %r8, %rax               /* return info                */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
