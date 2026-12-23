/*
 * trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular (diagonal=1, only strictly lower part stored)
 * B is m x n, row-major, overwritten with result
 * A and B do not overlap. m, n >= 1.
 *
 * System V AMD64 ABI:
 *   m        -> RDI
 *   n        -> RSI
 *   alpha    -> XMM0
 *   A        -> RDX
 *   B        -> RCX
 */

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to callee-saved registers */
    mov     %rdi, %r12          /* R12 = m */
    mov     %rsi, %r13          /* R13 = n */
    mov     %rdx, %r14          /* R14 = A (base) */
    mov     %rcx, %r15          /* R15 = B (base) */

    /* Compute byte strides: m8 = m*8, n8 = n*8 */
    mov     %r12, %r8
    shl     $3, %r8             /* R8 = m8 */
    mov     %r13, %r9
    shl     $3, %r9             /* R9 = n8 */

    /* Broadcast alpha to YMM0 (4 doubles) */
    vbroadcastsd    %xmm0, %ymm0    /* YMM0 = alpha_vec */
    /* Original alpha stays in XMM0 for scalar remainder */

    /* Compute n_full = n & ~3 (largest multiple of 4 <= n) */
    mov     %r13, %r10
    and     $-4, %r10           /* R10 = n_full */

    /* Initialize outer loop index i = 0 */
    xor     %rbx, %rbx          /* RBX = i = 0 */

.L_outer_loop:
    /* Check if i >= m */
    cmp     %r12, %rbx
    jge     .L_outer_done

    /* base_B_i = B + i * n8 */
    mov     %rbx, %rax
    imul    %r9, %rax           /* RAX = i * n8 */
    add     %r15, %rax
    mov     %rax, %rdx          /* RDX = base_B_i */

    /* A_col_base = A + i * 8 */
    lea     (%r14,%rbx,8), %rcx /* RCX = A_col_base */

    /* Compute A_ptr_base = A_col_base + (i+1)*m8 once per i */
    mov     %rbx, %rax
    imul    %r8, %rax           /* RAX = i * m8 */
    add     %r8, %rax           /* RAX = (i+1)*m8 */
    add     %rcx, %rax          /* RAX = A_col_base + (i+1)*m8 */
    mov     %rax, %rbp          /* RBP = A_ptr_base */

    /* Vector column loop: process 4 columns at a time */
    xor     %r11, %r11          /* R11 = j_base = 0 */

.L_vec_col_loop:
    cmp     %r10, %r11
    jge     .L_vec_col_done

    /* Load B[i][j_base : j_base+4] into YMM1 */
    vmovupd (%rdx,%r11,8), %ymm1

    /* Compute remaining rows count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                /* RAX = m - i - 1 */
    test    %rax, %rax
    jle     .L_vec_no_k_loop    /* Skip k-loop if no remaining rows */

    /* Initialize pointers for k-loop */
    mov     %rbp, %rsi          /* RSI = A_ptr = A_ptr_base */
    lea     (%rdx,%r9), %rdi    /* RDI = B + (i+1)*n8 */
    lea     (%rdi,%r11,8), %rdi /* RDI = B_ptr = B + (i+1)*n8 + j_base*8 */

    /* Use RAX as loop counter (already holds count) */
.L_vec_k_loop:
    vbroadcastsd (%rsi), %ymm2      /* Broadcast A[k][i] */
    vmovupd      (%rdi), %ymm3      /* Load B[k][j_base..j_base+3] */
    vfmadd231pd  %ymm3, %ymm2, %ymm1 /* YMM1 += YMM2 * YMM3 */
    add     %r8, %rsi               /* A_ptr += m8 */
    add     %r9, %rdi               /* B_ptr += n8 */
    dec     %rax
    jne     .L_vec_k_loop

.L_vec_no_k_loop:
    /* Multiply accumulator by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result to B[i][j_base..j_base+3] */
    vmovupd %ymm1, (%rdx,%r11,8)

    /* Next column block */
    add     $4, %r11
    jmp     .L_vec_col_loop

.L_vec_col_done:
    /* Scalar remainder loop: columns n_full .. n-1 */
    mov     %r10, %r11          /* R11 = j_base = n_full */

.L_scalar_col_loop:
    cmp     %r13, %r11
    jge     .L_scalar_col_done

    /* Load B[i][j_base] into XMM1 */
    vmovsd  (%rdx,%r11,8), %xmm1

    /* Compute count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                /* RAX = m - i - 1 */
    test    %rax, %rax
    jle     .L_scalar_no_k_loop

    /* Initialize pointers for scalar k-loop */
    mov     %rbp, %rsi          /* RSI = A_ptr */
    lea     (%rdx,%r9), %rdi    /* RDI = B + (i+1)*n8 */
    lea     (%rdi,%r11,8), %rdi /* RDI = B_ptr */

    /* Use RAX as loop counter */
.L_scalar_k_loop:
    vmovsd (%rsi), %xmm2        /* XMM2 = A[k][i] */
    vmovsd (%rdi), %xmm3        /* XMM3 = B[k][j_base] */
    vmulsd %xmm3, %xmm2, %xmm2  /* XMM2 = A[k][i] * B[k][j_base] */
    vaddsd %xmm2, %xmm1, %xmm1  /* XMM1 += XMM2 */
    add     %r8, %rsi           /* A_ptr += m8 */
    add     %r9, %rdi           /* B_ptr += n8 */
    dec     %rax
    jne     .L_scalar_k_loop

.L_scalar_no_k_loop:
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* Store result */
    vmovsd  %xmm1, (%rdx,%r11,8)

    /* Next column */
    inc     %r11
    jmp     .L_scalar_col_loop

.L_scalar_col_done:
    /* Next row */
    inc     %rbx
    jmp     .L_outer_loop

.L_outer_done:
    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size trmm, .-trmm
