/*
 *  lu(n, A, ipiv)   -- in-place LU factorisation with partial pivoting.
 *
 *  System V AMD64:  n = %rdi, A = %rsi, ipiv = %rdx, result = %rax.
 *
 *  Reference C of the implemented algorithm:
 *
 *    long p, info = 0;
 *    for (k = 0; k < n; ++k) {
 *        p = k;                                     / * min argmax |A[i][k]| */
 *        for (i = k+1; i < n; ++i)
 *            if (fabs(A[i*n+k]) > fabs(A[p*n+k])) p = i;
 *        ipiv[k] = p;
 *        if (A[p*n+k] == 0.0) {                     / * no swap, no divide */
 *            if (info == 0) info = k+1;
 *            continue;
 *        }
 *        if (p != k) swap whole rows k and p;
 *        for (i = k+1; i < n; ++i)                  / * strided: 8*n steps */
 *            A[i*n+k] /= A[k*n+k];
 *        for (i = k+1; i < n; ++i)
 *            for (j = k+1; j < n; ++j)
 *                A[i*n+j] -= A[i*n+k] * A[k*n+j];
 *    }
 *    return info;
 *
 *  Registers:
 *    %rbx = n,  %rbp = A,  %r12 = ipiv,  %r13 = k,  %r14 = 8*n (row stride),
 *    %rax = info,  %r15 = p,  %r8 = &A[k][k],  %r10 = &A[k][0],  %r11 = scratch.
 */

    .text
    .globl lu
    .type   lu, @function

lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx               /* n              */
    movq    %rsi, %rbp               /* A              */
    movq    %rdx, %r12               /* ipiv           */
    xorq    %rax, %rax               /* info = 0       */
    xorq    %r13, %r13               /* k = 0          */
    leaq    (,%rbx,8), %r14          /* r14 = 8*n      */

/* ------------------------------------------------------------------ */
.Lk_loop:
    cmpq    %rbx, %r13
    jge     .Ldone

    movq    %r13, %r10
    imulq   %r14, %r10
    addq    %rbp, %r10               /* r10 = &A[k][0] */
    leaq    (%r10,%r13,8), %r8       /* r8  = &A[k][k] */

    /* ---- pivot search: smallest argmax of |A[i][k]|, i = k .. n-1 ---- */
    vmovsd  (%r8), %xmm0
    vandpd  .Labs(%rip), %xmm0, %xmm0        /* best = |A[k][k]|      */
    movq    %r13, %r15                       /* p = k                 */
    movq    %r13, %r9                        /* i = k                 */
    movq    %r8, %r11                        /* ptr = &A[i][k]        */
.Lsearch:
    vmovsd  (%r11), %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1
    vcomisd %xmm0, %xmm1                     /* |A[i][k]| ? best      */
    jbe     .Lsearch_next                    /* keep the first maximum*/
    vmovapd %xmm1, %xmm0
    movq    %r9, %r15
.Lsearch_next:
    incq    %r9
    addq    %r14, %r11                       /* next row (stride)     */
    cmpq    %rbx, %r9
    jl      .Lsearch

    movq    %r15, (%r12,%r13,8)              /* ipiv[k] = p           */

    /* ---- zero pivot? (best == 0  <=>  whole column is zero) ---- */
    vpxor   %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm0
    jne     .Lpivot_ok
    jp      .Lpivot_ok                       /* NaN is not a zero pivot */
    testq   %rax, %rax
    jnz     .Lsingular
    leaq    1(%r13), %rax                    /* info = k+1 (first)  */
.Lsingular:
    incq    %r13
    jmp     .Lk_loop

/* ---------------------------- swap rows k and p --------------------- */
.Lpivot_ok:
    cmpq    %r13, %r15
    je      .Lno_swap
    movq    %r10, %rsi                       /* &A[k][0]              */
    movq    %r15, %rdi
    imulq   %r14, %rdi
    addq    %rbp, %rdi                       /* &A[p][0]              */
    movq    %rbx, %rcx                       /* n elements per row    */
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

/* ------- multipliers: A[i][k] /= A[k][k], i = k+1 .. n-1 ------------ */
/* IMPORTANT: the column elements are strided by 8*n, never contiguous. */
.Lno_swap:
    vmovsd  (%r8), %xmm3                     /* pivot                 */
    leaq    (%r8,%r14), %rdi                 /* &A[k+1][k]            */
    movq    %rbx, %rcx
    subq    %r13, %rcx
    decq    %rcx                             /* n-k-1 multipliers     */
    testq   %rcx, %rcx
    jle     .Ldiv_done
.Ldiv:
    vmovsd  (%rdi), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    %r14, %rdi                       /* next row in the column*/
    decq    %rcx
    jnz     .Ldiv
.Ldiv_done:

/* -------------------- trailing submatrix update --------------------- */
    movq    %rbx, %r9
    subq    %r13, %r9
    decq    %r9                              /* rows: n-k-1           */
    testq   %r9, %r9
    jle     .Lupd_done
    leaq    8(%r8), %r11                     /* &A[k][k+1]            */
    leaq    (%r8,%r14), %rdi                 /* &A[k+1][k]            */
.Lupd_row:
    vbroadcastsd (%rdi), %ymm3               /* multiplier A[i][k]    */
    leaq    8(%rdi), %rsi                    /* &A[i][k+1]            */
    movq    %r11, %rdx                       /* &A[k][k+1]            */
    movq    %rbx, %rcx
    subq    %r13, %rcx
    decq    %rcx                             /* columns: n-k-1        */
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
    addq    %r14, %rdi                       /* next row              */
    decq    %r9
    jnz     .Lupd_row

.Lupd_done:
    incq    %r13
    jmp     .Lk_loop

/* ------------------------------------------------------------------ */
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
