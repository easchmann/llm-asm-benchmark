/* lu(long n, double *A, long *ipiv)
 *
 * LU decomposition with partial pivoting.
 *   rdi = n, rsi = A (row-major n x n), rdx = ipiv
 *   returns info in rax.
 *
 * Register usage:
 *   rbx = n, r12 = A, r13 = ipiv, r14 = k, rsi = info
 *   r8  = &A[k*n+k] (kept for the whole k iteration)
 *   rax, rcx, rdx, rdi, r9, r10, r11, r15 = scratch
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
    movq    %rdi, %rbx              /* n */
    movq    %rsi, %r12              /* A */
    movq    %rdx, %r13              /* ipiv */
    xorl    %esi, %esi              /* info = 0 */
    xorl    %r14d, %r14d            /* k = 0 */

.Lk_test:
    cmpq    %rbx, %r14
    jge     .Ldone

    /* ---- pivot search: p = argmax_{i >= k} |A[i*n+k]| ---- */
    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax              /* k*n + k */
    leaq    (%r12,%rax,8), %r8      /* r8 = &A[k*n+k] (rests of row/base) */
    vmovsd  (%r8), %xmm0
    vpand   .Labsmask(%rip), %xmm0, %xmm1   /* best = |A[k*n+k]| */
    movq    %r14, %r15              /* p = k */
    leaq    1(%r14), %rcx           /* i = k+1 */
    cmpq    %rbx, %rcx
    jge     .Lpiv_done
    movq    %rbx, %r10
    salq    $3, %r10                /* row stride in bytes */
    leaq    (%r8,%r10), %r9         /* &A[(k+1)*n + k] */
.Lpiv_loop:
    vmovsd  (%r9), %xmm0
    vpand   .Labsmask(%rip), %xmm0, %xmm0   /* |A[i*n+k]| */
    vucomisd %xmm1, %xmm0
    jbe     .Lpiv_next              /* |Ai| <= best (or unordered): keep */
    movq    %rcx, %r15              /* p = i */
    vmovapd %xmm0, %xmm1            /* best = |Ai| */
.Lpiv_next:
    addq    %r10, %r9
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lpiv_loop
.Lpiv_done:
    movq    %r15, (%r13,%r14,8)     /* ipiv[k] = p */

    /* ---- test A[p*n+k] != 0.0 ---- */
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax
    leaq    (%r12,%rax,8), %r9      /* r9 = &A[p*n+k] */
    vmovsd  (%r9), %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnonzero               /* NaN: C says != 0 -> nonzero */
    jne     .Lnonzero
    /* zero pivot: remember first singular column */
    testq   %rsi, %rsi
    jnz     .Lupdate
    leaq    1(%r14), %rsi           /* info = k + 1 */
    jmp     .Lupdate

.Lnonzero:
    /* ---- swap rows k and p if needed ---- */
    cmpq    %r15, %r14
    je      .Lnoswap
    movq    %r14, %rax
    salq    $3, %rax
    movq    %r8, %r10
    subq    %rax, %r10              /* &A[k*n] */
    movq    %r9, %r11
    subq    %rax, %r11              /* &A[p*n] */
    xorl    %ecx, %ecx              /* j = 0 */
.Lswap4:
    leaq    4(%rcx), %rax
    cmpq    %rbx, %rax
    jg      .Lswap_tail_test
    vmovupd (%r10,%rcx,8), %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd %ymm1, (%r10,%rcx,8)
    vmovupd %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswap4
.Lswap_tail_test:
    cmpq    %rbx, %rcx
    jge     .Lnoswap
.Lswap_tail:
    vmovsd  (%r10,%rcx,8), %xmm0
    vmovsd  (%r11,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r10,%rcx,8)
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lswap_tail
.Lnoswap:
    /* ---- scale column: A[i*n+k] /= A[k*n+k], i = k+1..n-1 ---- */
    vmovsd  (%r8), %xmm3            /* pivot A[k*n+k] */
    leaq    1(%r14), %rcx
    cmpq    %rbx, %rcx
    jge     .Lupdate
    movq    %rbx, %r10
    salq    $3, %r10                /* row stride */
    leaq    (%r8,%r10), %r9         /* &A[(k+1)*n + k] */
.Ldiv_loop:
    vmovsd  (%r9), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    %r10, %r9
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Ldiv_loop

.Lupdate:
    /* ---- trailing update: A[i][j] -= A[i][k] * A[k][j] ---- */
    leaq    1(%r14), %rcx           /* i = k+1 */
    cmpq    %rbx, %rcx
    jge     .Lnext_k
    movq    %rbx, %r9
    salq    $3, %r9                 /* row stride in bytes */
    leaq    8(%r8), %r10            /* r10 = &A[k*n + k+1] */
    leaq    (%r8,%r9), %rdi         /* rdi = &A[i*n + k], walks down rows */
    movq    %rbx, %r11
    subq    %rcx, %r11              /* m = n - (k+1) columns to update */
.Lupd_iloop:
    vbroadcastsd (%rdi), %ymm0      /* factor = A[i*n+k] */
    leaq    8(%rdi), %rax           /* rax = &A[i*n + k+1] */
    xorl    %edx, %edx              /* j offset = 0 */
.Lupd_j4:
    leaq    4(%rdx), %r15
    cmpq    %r11, %r15
    jg      .Lupd_tail_test
    vmovupd (%rax,%rdx,8), %ymm2
    vmulpd  (%r10,%rdx,8), %ymm0, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2     /* rowi[0..3] -= factor * rowk[0..3] */
    vmovupd %ymm2, (%rax,%rdx,8)
    addq    $4, %rdx
    jmp     .Lupd_j4
.Lupd_tail_test:
    cmpq    %r11, %rdx
    jge     .Lupd_next_i
.Lupd_tail:
    vmovsd  (%rax,%rdx,8), %xmm2
    vmulsd  (%r10,%rdx,8), %xmm0, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%rdx,8)
    incq    %rdx
    cmpq    %r11, %rdx
    jl      .Lupd_tail
.Lupd_next_i:
    addq    %r9, %rdi               /* next row's &A[i*n+k] */
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lupd_iloop

.Lnext_k:
    incq    %r14
    jmp     .Lk_test

.Ldone:
    movq    %rsi, %rax              /* return info */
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
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
