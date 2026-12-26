/* long lu(long n, double *A, long *ipiv)
 *
 * LU factorization (row-major) with partial pivoting.
 *   rdi = n, rsi = A, rdx = ipiv
 * Returns info in rax.
 *
 * Register usage (callee-saved):
 *   rbx = k
 *   r12 = A
 *   r13 = ipiv
 *   r14 = n
 *   r15 = info
 *   rbp = flag: 1 if column k had a nonzero pivot (do division), else 0
 * Other:
 *   rcx = 8*n (row stride in bytes)
 *   rsi = &A[k][0]  (base of current row k)
 *   r10 = A + n*8*n (one past end of matrix)
 */
    .text
    .globl  lu
    .type   lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rsi, %r12              # A
    movq    %rdx, %r13              # ipiv
    movq    %rdi, %r14              # n
    leaq    (,%rdi,8), %rcx         # rcx = 8*n
    xorl    %r15d, %r15d            # info = 0
    xorl    %ebx, %ebx              # k = 0
    movq    %r12, %rsi              # rsi = &A[0][0]
    movq    %r14, %r10
    imulq   %rcx, %r10
    addq    %r12, %r10              # r10 = A + n*8*n

/* ------------------------- loop over k ------------------------- */
    .p2align 4
.Lkloop:
    cmpq    %r14, %rbx
    jae     .Ldone

    /* ---- pivot search: p = argmax_{i>=k} |A[i][k]| (smallest on ties) ---- */
    leaq    (%rsi,%rbx,8), %r8      # r8 = &A[k][k]
    vmovsd  (%r8), %xmm0
    vandpd  .Labs(%rip), %xmm0, %xmm0   # curmax = |A[k][k]|
    movq    %r8, %rdx               # best pointer = &A[k][k]
    movq    %rbx, %rdi              # p = k
    leaq    (%r10,%rbx,8), %r11     # end = &A[n][k]
    leaq    (%r8,%rcx), %r9         # ptr = &A[k+1][k]
    leaq    1(%rbx), %rax           # i = k+1
    .p2align 4
.Lsearch:
    cmpq    %r11, %r9
    jae     .Lsearch_done
    vmovsd  (%r9), %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1
    vucomisd %xmm0, %xmm1           # |A[i][k]] ? curmax
    jbe     .Lsearch_next           # keep first (smallest index) maximum
    vmovapd %xmm1, %xmm0
    movq    %r9, %rdx
    movq    %rax, %rdi
.Lsearch_next:
    addq    %rcx, %r9
    addq    $1, %rax
    jmp     .Lsearch
.Lsearch_done:
    movq    %rdi, (%r13,%rbx,8)     # ipiv[k] = p

    /* ---- test A[p][k] != 0 ---- */
    vmovsd  (%rdx), %xmm2
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm2
    jp      .Lnonzero               # NaN counts as != 0
    jne     .Lnonzero

    /* singular pivot: no swap, no division */
    xorl    %ebp, %ebp
    testq   %r15, %r15
    jnz     .Lupdate
    leaq    1(%rbx), %r15           # info = k+1 (first singular col only)
    jmp     .Lupdate

    /* ---- nonzero pivot: swap rows k and p (all n columns) ---- */
.Lnonzero:
    movl    $1, %ebp
    cmpq    %rdx, %r8               # p == k ?
    je      .Lnoswap
    movq    %rbx, %rax
    shlq    $3, %rax                # 8*k
    movq    %rdx, %r9
    subq    %rax, %r9               # r9 = &A[p][0]
    movq    %rsi, %rax              # walk row k
    movq    %r9, %r11               # walk row p
    leaq    (%rsi,%rcx), %rdx       # row end = &A[k][n]
    leaq    -32(%rdx), %rdi
    .p2align 4
.Lswap4:
    cmpq    %rdi, %rax
    ja      .Lswap4_done
    vmovupd (%rax), %ymm0
    vmovupd (%r11), %ymm1
    vmovupd %ymm1, (%rax)
    vmovupd %ymm0, (%r11)
    addq    $32, %rax
    addq    $32, %r11
    jmp     .Lswap4
.Lswap4_done:
    leaq    -8(%rdx), %rdi
.Lswap1:
    cmpq    %rdi, %rax
    ja      .Lswap_done
    vmovsd  (%rax), %xmm0
    vmovsd  (%r11), %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  %xmm0, (%r11)
    addq    $8, %rax
    addq    $8, %r11
    jmp     .Lswap1
.Lswap_done:
.Lnoswap:
    vmovsd  (%rsi,%rbx,8), %xmm3    # pivot = A[k][k] (post-swap)

    /* ---- scale column and update trailing matrix ----
       for i = k+1..n-1:
           if pivot nonzero: A[i][k] /= A[k][k]
           for j = k+1..n-1: A[i][j] -= A[i][k]*A[k][j]              */
.Lupdate:
    leaq    (%rsi,%rcx), %r9        # &A[k+1][0]
    .p2align 4
.Lup_row:
    cmpq    %r10, %r9
    jae     .Lup_alldone
    vmovsd  (%r9,%rbx,8), %xmm0     # xmm0 = A[i][k]
    testq   %rbp, %rbp
    je      .Lnodiv
    vdivsd  %xmm3, %xmm0, %xmm0     # A[i][k] /= A[k][k]
    vmovsd  %xmm0, (%r9,%rbx,8)
.Lnodiv:
    vbroadcastsd %xmm0, %ymm1       # ymm1 = A[i][k] x4
    leaq    (%r9,%rbx,8), %rax
    addq    $8, %rax                # rax = &A[i][k+1]
    leaq    (%rsi,%rbx,8), %r8
    addq    $8, %r8                 # r8  = &A[k][k+1]
    leaq    (%r9,%rcx), %rdx        # rdx = &A[i][n] (row end)
    leaq    -32(%rdx), %rdi
    .p2align 4
.Lup4:
    cmpq    %rdi, %rax
    ja      .Lup4_done
    vmovupd (%r8), %ymm2            # A[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax), %ymm4
    vsubpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    addq    $32, %r8
    jmp     .Lup4
.Lup4_done:
    leaq    -8(%rdx), %rdi
.Lup1:
    cmpq    %rdi, %rax
    ja      .Lup1_done
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rax), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    addq    $8, %r8
    jmp     .Lup1
.Lup1_done:
    addq    %rcx, %r9               # next row i
    jmp     .Lup_row

.Lup_alldone:
    addq    %rcx, %rsi              # row k base -> row k+1 base
    addq    $1, %rbx
    jmp     .Lkloop

.Ldone:
    movq    %r15, %rax              # return info
    vzeroupper
    popq    %rbp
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
