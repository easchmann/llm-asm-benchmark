/* lu(n, A, ipiv)  --  in-place LU factorisation with partial pivoting.       */
/* System V AMD64:  n in %rdi,  A in %rsi,  ipiv in %rdx,  result in %rax.    */
/* A is row-major n x n.  On exit A holds L strictly below the diagonal and   */
/* U on and above it, ipiv holds the permutation indices, and the return      */
/* value is 0, or k+1 for the first singular step k.                          */
/*                                                                          */
/* Register map:                                                            */
/*   %rbx = n   %rbp = A   %r12 = ipiv   %r13 = k   %r14 = 8*n (row stride) */
/*   %rax = info   %r15 = p   %r8 = addr of A[k][k]   %r10 = addr of A[k][0]  */
/*   %r11 = scratch pointer                                                 */
/*                                                                          */
/* Used scratch registers:  %rcx %rdi %rsi %rdx %r9 %r11 and xmm/ymm regs.  */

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

    movq    %rdi, %rbx                   /* rbx = n                        */
    movq    %rsi, %rbp                   /* rbp = A                        */
    movq    %rdx, %r12                   /* r12 = ipiv                     */
    xorq    %rax, %rax                   /* info = 0                       */
    xorq    %r13, %r13                   /* k = 0                          */
    leaq    (,%rbx,8), %r14              /* r14 = 8*n                      */

/* ------------------------- main elimination loop ------------------- */
.Lk_loop:
    cmpq    %rbx, %r13
    jge     .Ldone

    movq    %r13, %r10
    imulq   %r14, %r10                   /* r10 = k * 8*n                  */
    addq    %rbp, %r10                   /* r10 = addr of A[k][0]          */
    leaq    (%r10,%r13,8), %r8           /* r8  = addr of A[k][k]          */

    /* ------ pivot search: smallest index of max |A[i][k]|, i >= k ----- */
    vmovsd  (%r8), %xmm0                 /* xmm0 = A[k][k]                 */
    vandpd  .Labs(%rip), %xmm0, %xmm0    /* xmm0 = |A[k][k]|               */
    movq    %r13, %r15                   /* p = k                          */
    movq    %r13, %r9                    /* i = k                          */
    movq    %r8, %r11                    /* ptr = addr of A[i][k]          */
.Lsearch:
    vmovsd  (%r11), %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1    /* xmm1 = |A[i][k]|               */
    vcomisd %xmm0, %xmm1                 /* |A[i][k]|  against  best       */
    jbe     .Lsearch_next                /* strict greater keeps first max */
    vmovapd %xmm1, %xmm0
    movq    %r9, %r15
.Lsearch_next:
    incq    %r9
    addq    %r14, %r11                   /* next row in this column        */
    cmpq    %rbx, %r9
    jl      .Lsearch

    movq    %r15, (%r12,%r13,8)          /* ipiv[k] = p                    */

    /* ----------- detect a zero pivot (whole column is zero) ---------- */
    vpxor   %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm0                 /* best  against  0.0             */
    jne     .Lpivot_ok
    jp      .Lpivot_ok                   /* NaN is not a zero pivot        */
    testq   %rax, %rax                   /* keep the first singular index  */
    jnz     .Lsingular
    leaq    1(%r13), %rax                /* info = k + 1                   */
.Lsingular:
    incq    %r13                         /* no swap, no divide             */
    jmp     .Lk_loop

/* ------------------------ interchange rows k and p ------------------ */
.Lpivot_ok:
    cmpq    %r13, %r15
    je      .Lno_swap
    movq    %r10, %rsi                   /* rsi = addr of A[k][0]          */
    movq    %r15, %rdi
    imulq   %r14, %rdi
    addq    %rbp, %rdi                   /* rdi = addr of A[p][0]          */
    movq    %rbx, %rcx                   /* n elements per row             */
.Lswap:
    cmpq    $4, %rcx
    jl      .Lswap_tail
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lswap
.Lswap_tail:
    testq   %rcx, %rcx
    jz      .Lno_swap
.Lswap_scalar:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdi), %xmm4
    vmovsd  %xmm4, (%rsi)
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lswap_scalar

/* ------- multipliers  A[i][k] = A[i][k] / A[k][k],  i > k ------------ */
/* These elements are strided by 8*n, so the loop is scalar.              */
.Lno_swap:
    vmovsd  (%r8), %xmm3                 /* xmm3 = pivot A[k][k]           */
    leaq    (%r8,%r14), %rdi             /* rdi = addr of A[k+1][k]        */
    movq    %rbx, %rcx
    subq    %r13, %rcx
    decq    %rcx                         /* n - k - 1 multipliers          */
    testq   %rcx, %rcx
    jle     .Ldiv_done
.Ldiv:
    vmovsd  (%rdi), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    %r14, %rdi
    decq    %rcx
    jnz     .Ldiv
.Ldiv_done:

/* ---------------- trailing submatrix update ------------------------- */
    movq    %rbx, %r9
    subq    %r13, %r9
    decq    %r9                          /* n - k - 1 rows                 */
    testq   %r9, %r9
    jle     .Lupd_done
    leaq    8(%r8), %r11                 /* r11 = addr of A[k][k+1]        */
    leaq    (%r8,%r14), %rdi             /* rdi = addr of A[k+1][k]        */
.Lupd_row:
    vbroadcastsd (%rdi), %ymm3           /* multiplier A[i][k]             */
    leaq    8(%rdi), %rsi                /* rsi = addr of A[i][k+1]        */
    movq    %r11, %rdx                   /* rdx = addr of A[k][k+1]        */
    movq    %rbx, %rcx
    subq    %r13, %rcx
    decq    %rcx                         /* n - k - 1 columns              */
.Lupd:
    cmpq    $8, %rcx
    jl      .Lupd4
    vmovupd (%rdx), %ymm0
    vmovupd 32(%rdx), %ymm4
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm2, 32(%rsi)
    addq    $64, %rdx
    addq    $64, %rsi
    subq    $8, %rcx
    jmp     .Lupd
.Lupd4:
    cmpq    $4, %rcx
    jl      .Lupd_edges
    vmovupd (%rdx), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
.Lupd_edges:
    testq   %rcx, %rcx
    jz      .Lupd_row_done
.Lupd_scalar:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lupd_scalar
.Lupd_row_done:
    addq    %r14, %rdi                   /* next row of the multiplier col */
    decq    %r9
    jnz     .Lupd_row

.Lupd_done:
    incq    %r13
    jmp     .Lk_loop

/* ------------------------------------------------------------------- */
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .align 32
.Labs:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
