/*
 * syrk: C = alpha * A * A^T + beta * C (lower triangle only)
 * C is n x n, A is n x m, both row-major.
 * Only the lower triangle of C (j <= i) is updated.
 * Uses AVX2 (256-bit) for vectorized dot products.
 */
.section .text
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    /* Save callee-saved register RBX (used for n) */
    push    %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    /* Move arguments to convenient registers:
       RDI=n, RSI=m, XMM0=alpha, XMM1=beta, RDX=C, RCX=A */
    mov     %rdi, %rbx        /* n (callee-saved) */
    mov     %rsi, %r11        /* m */
    mov     %rdx, %r8         /* C */
    mov     %rcx, %r9         /* A */
    /* Save alpha and beta in XMM registers (xmm6, xmm7) using legacy movsd */
    movsd   %xmm0, %xmm6      /* alpha */
    movsd   %xmm1, %xmm7      /* beta */

    xor     %rdi, %rdi        /* i = 0 */
.loop_i:
    cmp     %rdi, %rbx
    jge     .end_i

    xor     %rsi, %rsi        /* j = 0 */
.loop_j:
    cmp     %rsi, %rdi
    jg      .end_j            /* only lower triangle (j <= i) */

    /* Compute row pointers: row_i = A + i*m, row_j = A + j*m */
    mov     %rdi, %rax
    imul    %r11, %rax                /* i*m */
    lea     (%r9, %rax, 8), %rdx      /* row_i (A + i*m*8) */

    mov     %rsi, %rax
    imul    %r11, %rax                /* j*m */
    lea     (%r9, %rax, 8), %rcx      /* row_j (A + j*m*8) */

    /* Vector loop limit: m-4 */
    mov     %r11, %r10
    sub     $4, %r10                  /* m-4 (signed, may be negative) */

    /* Dot product of row_i and row_j */
    vxorpd  %ymm0, %ymm0, %ymm0       /* vector sum (4 doubles) */
    vxorpd  %xmm2, %xmm2, %xmm2       /* scalar sum */
    xor     %rax, %rax                /* k = 0 */

.vector_loop:
    cmp     %rax, %r10
    jg      .vector_done              /* exit if k > m-4 */
    vmovupd (%rdx, %rax, 8), %ymm3    /* load 4 doubles from row_i */
    vmovupd (%rcx, %rax, 8), %ymm4    /* load 4 doubles from row_j */
    vmulpd  %ymm4, %ymm3, %ymm3       /* multiply */
    vaddpd  %ymm3, %ymm0, %ymm0       /* accumulate */
    add     $4, %rax
    jmp     .vector_loop
.vector_done:

    /* Horizontal sum of %ymm0 into %xmm2 */
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2       /* xmm2 = total dot product */

    /* Scalar tail for remaining k (k < m) */
    cmp     %rax, %r11
    jge     .dot_done
.scalar_loop:
    vmovsd  (%rdx, %rax, 8), %xmm3
    vmovsd  (%rcx, %rax, 8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    cmp     %rax, %r11
    jl      .scalar_loop
.dot_done:

    /* C[i][j] = beta * C[i][j] + alpha * sum */
    mov     %rdi, %rax
    imul    %rbx, %rax                /* i*n */
    add     %rsi, %rax                /* i*n + j */
    lea     (%r8, %rax, 8), %rdx      /* address of C[i][j] */

    vmovsd  (%rdx), %xmm3             /* load C[i][j] */
    vmulsd  %xmm7, %xmm3, %xmm3       /* beta * C */
    vmulsd  %xmm6, %xmm2, %xmm2       /* alpha * sum */
    vaddsd  %xmm2, %xmm3, %xmm3       /* result */
    vmovsd  %xmm3, (%rdx)             /* store */

    inc     %rsi
    jmp     .loop_j
.end_j:
    inc     %rdi
    jmp     .loop_i
.end_i:

    pop     %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size syrk, .-syrk
