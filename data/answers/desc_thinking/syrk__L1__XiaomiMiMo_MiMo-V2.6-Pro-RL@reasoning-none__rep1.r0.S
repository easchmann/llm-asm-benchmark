/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A)
 *
 *  Computes  C = beta * C + alpha * (A * A^T)
 *  updating only the lower triangle of the n x n row-major matrix C
 *  (entries C[i][j] with j <= i); entries above the diagonal are untouched.
 *
 *  System V AMD64 calling convention:
 *      rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rax                    /* stack-alignment padding (popped at exit) */

    /* ---- move arguments into long-lived registers ---- */
    mov     %rdi, %r14              /* r14 = n */
    mov     %rsi, %r13              /* r13 = m */
    movapd  %xmm0, %xmm8            /* xmm8 = alpha */
    movapd  %xmm1, %xmm9            /* xmm9 = beta  */
    mov     %rdx, %rbx              /* rbx = C base */
    mov     %rcx, %r15              /* r15 = A base */

    xor     %r12, %r12              /* r12 = i = 0 */

.L_i_loop:
    cmp     %r14, %r12
    jge     .L_exit

    /* row pointers for row i */
    mov     %r12, %rax
    imul    %r14, %rax              /* rax = i * n */
    lea     (%rbx,%rax,8), %r10     /* r10 = &C[i][0] */

    mov     %r12, %rax
    imul    %r13, %rax              /* rax = i * m */
    lea     (%r15,%rax,8), %r11     /* r11 = &A[i][0] */

    xor     %ecx, %ecx              /* rcx = j = 0 */

.L_j_loop:
    cmp     %r12, %rcx
    jg      .L_end_j

    /* row pointer of A[j] */
    mov     %rcx, %rax
    imul    %r13, %rax              /* rax = j * m */
    lea     (%r15,%rax,8), %r8      /* r8  = &A[j][0] */

    /* ---------- dot = sum_k A[i][k] * A[j][k],  k = 0 .. m-1 ---------- */
    xor     %eax, %eax              /* rax = k = 0 */
    xorpd   %xmm4, %xmm4
    xorpd   %xmm5, %xmm5
    xorpd   %xmm6, %xmm6
    xorpd   %xmm7, %xmm7

.L_k_loop:
    mov     %r13, %rdx
    sub     %rax, %rdx              /* rdx = m - k, remaining */
    cmp     $8, %rdx
    jl      .L_k_tail_block

    /* 8 doubles per iteration (4 x movupd pairs) */
    movupd  (%r11,%rax,8),   %xmm0
    movupd  (%r8,%rax,8),    %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm4

    movupd  16(%r11,%rax,8), %xmm2
    movupd  16(%r8,%rax,8),  %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm5

    movupd  32(%r11,%rax,8), %xmm0
    movupd  32(%r8,%rax,8),  %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm6

    movupd  48(%r11,%rax,8), %xmm2
    movupd  48(%r8,%rax,8),  %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm7

    add     $8, %rax
    jmp     .L_k_loop

.L_k_tail_block:
    test    %rdx, %rdx
    jle     .L_k_reduce

.L_k_tail_loop:                     /* 1..7 leftovers -> scalar */
    movsd   (%r11,%rax,8), %xmm0
    mulsd   (%r8,%rax,8),  %xmm0
    addsd   %xmm0, %xmm4
    inc     %rax
    dec     %rdx
    jg      .L_k_tail_loop

.L_k_reduce:
    /* horizontal reduce of the 2-lane accumulators */
    addpd   %xmm5, %xmm4
    addpd   %xmm7, %xmm6
    addpd   %xmm6, %xmm4
    movhlps %xmm4, %xmm0
    addsd   %xmm4, %xmm0            /* xmm0[0] = dot */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm9, %xmm1            /* beta * C[i][j] */
    mulsd   %xmm8, %xmm0            /* alpha * dot    */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    inc     %rcx
    jmp     .L_j_loop

.L_end_j:
    inc     %r12
    jmp     .L_i_loop

.L_exit:
    pop     %rax
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
