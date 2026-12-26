/* lu.S
 *
 * long lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorisation of the row-major n x n matrix A with
 * partial pivoting (Doolittle algorithm).  On return the strictly
 * lower triangle of A holds L (unit diagonal implicit), the upper
 * triangle holds U, and ipiv[k] is the pivot row chosen in step k.
 *
 * Returns 0 on success, or k+1 where k is the first column whose
 * largest (in absolute value) pivot candidate was zero.
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = A, rdx = ipiv, result in rax.
 *
 * Register use inside the function:
 *   r12 = n          r13 = A           r14 = ipiv
 *   r15 = row stride in bytes (= 8*n)
 *   rbx = k (column loop counter)
 *   rbp = result: 0, or (first zero-pivot column) + 1
 *   rsi = &A[k][0] (current pivot row)
 *   xmm7 = 0x7fff... absolute-value mask
 */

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

    movq    %rdi, %r12              /* r12 = n                    */
    movq    %rsi, %r13              /* r13 = A                    */
    movq    %rdx, %r14              /* r14 = ipiv                 */
    movq    %rdi, %r15
    shlq    $3, %r15                /* r15 = 8*n = row stride     */
    xorl    %ebx, %ebx              /* rbx = k = 0                */
    xorl    %ebp, %ebp              /* rbp = result (0 = success) */
    vmovupd .Labsmask(%rip), %xmm7  /* mask for |x|               */

/* ---------------- column loop k = 0 .. n-1 ---------------------- */
.Lkloop:
    cmpq    %r12, %rbx
    jge     .Ldone                  /* k >= n: finished           */

    /* rsi = &A[k][0] = A + k*rowStride */
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax), %rsi

    /* ---- pivot search: p = argmax_{i>=k} |A[i][k]| ------------- */
    leaq    (%rsi,%rbx,8), %rcx     /* rcx = &A[i][k]             */
    vmovsd  (%rcx), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     /* xmm1 = |A[k][k]| = best    */
    movq    %rbx, %r9               /* r9 = p = k                 */
    leaq    1(%rbx), %r8            /* r8 = i = k+1               */
    addq    %r15, %rcx
.Lscan:
    cmpq    %r12, %r8
    jge     .Lscand
    vmovsd  (%rcx), %xmm2
    vandpd  %xmm7, %xmm2, %xmm2     /* |A[i][k]|                  */
    vcomisd %xmm1, %xmm2            /* flags := cur ? best        */
    jbe     .Lscannext              /* cur <= best: keep old
                                       (strictly greater wins, so
                                       the first maximum is kept) */
    vmovapd %xmm2, %xmm1
    movq    %r8, %r9
.Lscannext:
    incq    %r8
    addq    %r15, %rcx
    jmp     .Lscan
.Lscand:
    movq    %r9, (%r14,%rbx,8)      /* ipiv[k] = p                */

    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1           /* best == 0.0 ?              */
    jne     .Lpivot

    /* zero pivot: swap/divide/update nothing; record first such k */
    testq   %rbp, %rbp
    jne     1f
    leaq    1(%rbx), %rbp           /* result = k + 1             */
1:
    incq    %rbx
    jmp     .Lkloop

/* ---------------- swap rows k and p, all n columns -------------- */
.Lpivot:
    cmpq    %r9, %rbx
    je      .Lnoswap
    movq    %r9, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax), %rdi       /* rdi = &A[p][0]             */
    xorl    %ecx, %ecx              /* byte offset j              */
.Lswap4:                            /* 4 doubles per iteration    */
    leaq    32(%rcx), %rax
    cmpq    %r15, %rax
    jg      .Lswap1                 /* fewer than 4 left          */
    vmovupd (%rsi,%rcx), %ymm0
    vmovupd (%rdi,%rcx), %ymm2
    vmovupd %ymm2, (%rsi,%rcx)
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .Lswap4
.Lswap1:                            /* scalar tail                */
    cmpq    %r15, %rcx
    jge     .Lnoswap
    vmovsd  (%rsi,%rcx), %xmm0
    vmovsd  (%rdi,%rcx), %xmm2
    vmovsd  %xmm2, (%rsi,%rcx)
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .Lswap1
.Lnoswap:

/* ---- divide entries below the diagonal in column k ------------- */
    vmovsd  (%rsi,%rbx,8), %xmm2    /* xmm2 = pivot A[k][k]       */
    leaq    (%rsi,%rbx,8), %rcx
    addq    %r15, %rcx              /* rcx = &A[i][k], i = k+1    */
    leaq    1(%rbx), %r8
.Ldiv:
    cmpq    %r12, %r8
    jge     .Ldivd
    vmovsd  (%rcx), %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3     /* A[i][k] /= pivot           */
    vmovsd  %xmm3, (%rcx)
    addq    %r15, %rcx
    incq    %r8
    jmp     .Ldiv
.Ldivd:

/* ---- update: A[i][j] -= A[i][k] * A[k][j], i,j > k ------------- */
    leaq    (%rsi,%r15), %rdi       /* rdi = &A[i][0], i = k+1    */
    leaq    1(%rbx), %r8            /* r8  = i                    */
.Lupi:
    cmpq    %r12, %r8
    jge     .Lupd
    vbroadcastsd (%rdi,%rbx,8), %ymm4   /* ymm4 = L_ik = A[i][k]  */
    leaq    8(,%rbx,8), %rdx        /* rdx = 8*(k+1): column k+1  */
.Lupv:                              /* 4 doubles per iteration    */
    leaq    32(%rdx), %rax
    cmpq    %r15, %rax
    jg      .Lups
    vmovupd (%rdi,%rdx), %ymm5      /* A[i][j..j+3]               */
    vmovupd (%rsi,%rdx), %ymm6      /* A[k][j..j+3]               */
    vmulpd  %ymm4, %ymm6, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rdx)
    addq    $32, %rdx
    jmp     .Lupv
.Lups:                              /* scalar tail                */
    cmpq    %r15, %rdx
    jge     .Lupnext
    vmovsd  (%rdi,%rdx), %xmm5
    vmovsd  (%rsi,%rdx), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rdx)
    addq    $8, %rdx
    jmp     .Lups
.Lupnext:
    addq    %r15, %rdi              /* next row i                 */
    incq    %r8
    jmp     .Lupi
.Lupd:
    incq    %rbx
    jmp     .Lkloop

/* ---------------- epilogue -------------------------------------- */
.Ldone:
    vzeroupper
    movq    %rbp, %rax              /* 0, or first zero column +1 */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
