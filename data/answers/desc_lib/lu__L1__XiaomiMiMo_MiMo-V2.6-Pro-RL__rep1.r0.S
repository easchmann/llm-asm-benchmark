/* long lu(long n, double *A, long *ipiv);
 *
 * BaI32-bit partial pivoting LU factorization, in place.
 *   rdi = n, rsi = A (row-major n x n), rdx = ipiv (n longs)
 *   returns "info": 0 or the 1-based index of the first zero pivot.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses SSE2/AVX only, calls nothing.
 */

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8
    salq    $3, %r8                 /* r8 = 8*n : row stride in bytes   */
    xorl    %r15d, %r15d            /* info = 0                         */
    xorl    %r12d, %r12d            /* k    = 0                         */

.L_k:
    cmpq    %rdi, %r12
    jge     .L_ret

    /* r13 = &A[k][0] */
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%rsi,%rax), %r13

    /* ---------------- pivot search : max |A[i][k]| , i = k..n-1 ------- */
    leaq    (%r13,%r12,8), %rax         /* &A[k][k]          */
    movq    %rax, %r11
    addq    %r8, %r11                   /* &A[k+1][k]        */
    movq    %r12, %rbx                  /* p = k             */
    vmovsd  (%rax), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   /* best = |A[k][k]|  */
    movq    %r12, %r10                  /* i = k             */

.L_piv:
    incq    %r10
    cmpq    %rdi, %r10
    jge     .L_piv_end
    vmovsd  (%r11), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1   /* cur = |A[i][k]|   */
    vucomisd %xmm0, %xmm1               /* flags: cur ? best       */
    ja      .L_piv_new                  /* take only strictly larger
                                           -> smallest index on ties */
    addq    %r8, %r11
    jmp     .L_piv
.L_piv_new:
    vmovapd %xmm1, %xmm0
    movq    %r10, %rbx
    addq    %r8, %r11
    jmp     .L_piv
.L_piv_end:

    movq    %rbx, (%rdx,%r12,8)         /* ipiv[k] = p             */

    /* r9 = &A[p][0] */
    movq    %rbx, %rax
    imulq   %r8, %rax
    leaq    (%rsi,%rax), %r9

    /* if (A[p][k] != 0) : nonzero test on the magnitude bits,
       so that +-0 counts as zero and NaN counts as nonzero       */
    movq    (%r9,%r12,8), %rax
    movabsq $0x7FFFFFFFFFFFFFFF, %r11
    andq    %r11, %rax
    jne     .L_swap
    testl   %r15d, %r15d                /* info != 0 already?      */
    jne     .L_update
    leal    1(%r12), %r15d              /* info = k + 1            */
    jmp     .L_update

    /* ---------------- swap rows k and p, all n columns ---------------- */
.L_swap:
    movq    %rdi, %r11                  /* count = n               */
    movq    %r13, %rax
    movq    %r9,  %r10
.L_swp_4:
    cmpq    $4, %r11
    jl      .L_swp_2
    vmovupd (%rax), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd %ymm1, (%rax)
    vmovupd %ymm0, (%r10)
    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r11
    jmp     .L_swp_4
.L_swp_2:
    cmpq    $2, %r11
    jl      .L_swp_1
    vmovupd (%rax), %xmm0
    vmovupd (%r10), %xmm1
    vmovupd %xmm1, (%rax)
    vmovupd %xmm0, (%r10)
    addq    $16, %rax
    addq    $16, %r10
    subq    $2, %r11
.L_swp_1:
    testq   %r11, %r11
    jle     .L_swp_end
    vmovsd  (%rax), %xmm0
    vmovsd  (%r10), %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  %xmm0, (%r10)
.L_swp_end:

    /* ------- A[i][k] /= A[k][k]  for i = k+1 .. n-1  (column walk) ---- */
    vmovsd  (%r13,%r12,8), %xmm3        /* A[k][k] (after the swap) */
    leaq    1(%r12), %r10               /* i = k + 1                */
    movq    %r13, %r11
    addq    %r8, %r11                   /* &A[k+1][0]               */
.L_div:
    cmpq    %rdi, %r10
    jge     .L_update
    vmovsd  (%r11,%r12,8), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r12,8)
    addq    %r8, %r11
    incq    %r10
    jmp     .L_div

    /* ---- trailing update: A[i][j] -= A[i][k]*A[k][j], i,j > k -------- */
.L_update:
    leaq    1(%r12), %r14               /* i = k + 1                */
    movq    %r13, %r11
    addq    %r8, %r11                   /* r11 = &A[k+1][0]         */
    movq    %rdi, %rbx
    subq    %r12, %rbx
    decq    %rbx                        /* rbx = n - k - 1 columns  */
.L_i:
    cmpq    %rdi, %r14
    jge     .L_k_end
    vbroadcastsd (%r11,%r12,8), %ymm0   /* ymm0 = A[i][k]           */
    leaq    8(%r13,%r12,8), %r10        /* &A[k][k+1]               */
    leaq    8(%r11,%r12,8), %rax        /* &A[i][k+1]               */
    movq    %rbx, %r9                   /* remaining column count   */
.L_j4:
    cmpq    $4, %r9
    jl      .L_j2
    vmovupd (%r10), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1         /* A[k][j]*A[i][k]          */
    vmovupd (%rax), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %r10
    addq    $32, %rax
    subq    $4, %r9
    jmp     .L_j4
.L_j2:
    cmpq    $2, %r9
    jl      .L_j1
    vmovupd (%r10), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd (%rax), %xmm2
    vsubpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%rax)
    addq    $16, %r10
    addq    $16, %rax
    subq    $2, %r9
.L_j1:
    testq   %r9, %r9
    jle     .L_j_end
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
.L_j_end:
    addq    %r8, %r11
    incq    %r14
    jmp     .L_i

.L_k_end:
    incq    %r12
    jmp     .L_k

.L_ret:
    vzeroupper
    movq    %r15, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .p2align 5
.Labsmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
