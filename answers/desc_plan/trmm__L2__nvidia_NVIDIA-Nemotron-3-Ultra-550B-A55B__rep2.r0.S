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
    lea     (%r12,%r12,2), %r8      /* R8 = m*3 */
    lea     (%r13,%r13,2), %r9      /* R9 = n*3 */
    shl     $3, %r8                 /* R8 = m*8 (m8) */
    shl     $3, %r9                 /* R9 = n*8 (n8) */

    /* Broadcast alpha to YMM0 (4 doubles) */
    vbroadcastsd    %xmm0, %ymm0    /* YMM0 = alpha_vec */

    /* Save original alpha in XMM0 for scalar remainder */
    /* (already in XMM0 from argument) */

    /* Compute n_full = n & ~3 (largest multiple of 4 <= n) */
    mov     %r13, %r11
    and     $-4, %r11               /* R11 = n_full */

    /* Initialize outer loop index i = 0 */
    xor     %rbx, %rbx              /* RBX = i = 0 */

.L_outer_loop:
    /* Check if i >= m */
    cmp     %r12, %rbx
    jge     .L_outer_done

    /* base_B_i = B + i * n8 */
    mov     %rbx, %rax
    imul    %r9, %rax               /* RAX = i * n8 */
    add     %r15, %rax
    mov     %rax, %rdx              /* RDX = base_B_i */

    /* A_col_base = A + i * 8 */
    lea     (%r14,%rbx,8), %rcx     /* RCX = A_col_base */

    /* Initialize j_base = 0 for vector column loop */
    xor     %r10, %r10              /* R10 = j_base = 0 */

.L_vec_col_loop:
    /* Check if j_base >= n_full */
    cmp     %r11, %r10
    jge     .L_vec_col_done

    /* Load B[i][j_base : j_base+4] into YMM1 */
    vmovupd (%rdx,%r10,8), %ymm1    /* YMM1 = B[i][j_base..j_base+3] */

    /* Compute remaining rows count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                    /* RAX = m - i - 1 */
    test    %rax, %rax
    jle     .L_vec_no_k_loop        /* Skip k-loop if no remaining rows */

    /* Initialize pointers for k-loop */
    /* A_ptr = A_col_base + (i+1) * m8 */
    lea     (%rcx,%r8), %rsi        /* RSI = A_ptr = A + (i+1)*m + i */
    /* B_ptr = base_B_i + (i+1) * n8 + j_base * 8 */
    lea     (%rdx,%r9), %rdi        /* RDI = base_B_i + n8 */
    add     %r10, %rdi
    shl     $3, %rdi                /* RDI = base_B_i + (i+1)*n8 + j_base*8 */
    add     %r15, %rdi              /* Actually base_B_i already includes B base, so: */
    /* Correction: base_B_i = B + i*n8, so B_ptr = B + (i+1)*n8 + j_base*8 */
    /* We have RDI = base_B_i + n8 + j_base*8 = B + i*n8 + n8 + j_base*8 = B + (i+1)*n8 + j_base*8 */
    /* So the above is correct if we don't add %r15 again. Let me fix: */
    /* Actually base_B_i is in RDX = B + i*n8. So: */
    lea     (%rdx,%r9), %rdi        /* RDI = B + (i+1)*n8 */
    lea     (%rdi,%r10,8), %rdi     /* RDI = B + (i+1)*n8 + j_base*8 */

    mov     %rax, %r10              /* Use R10 as loop counter (clobbers j_base!) */
    /* Need to save j_base. Use another register or stack. */
    /* Plan uses R10 for j_base, but we need counter. Let's use RAX for counter and keep j_base in R10. */
    /* Actually the plan says: R10 = j_base, RAX = scratch. Let's use a different register for counter. */
    /* We have R11 = n_full (free during k-loop), or use stack. Let's use R11 for counter. */

    /* Restart k-loop setup with proper registers */
.L_vec_k_loop_setup:
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                    /* RAX = m - i - 1 */
    test    %rax, %rax
    jle     .L_vec_no_k_loop

    /* Save j_base (R10) to stack or use another reg. We'll use R11 for counter. */
    mov     %rax, %r11              /* R11 = count */
    lea     (%rcx,%r8), %rsi        /* RSI = A_ptr */
    lea     (%rdx,%r9), %rdi        /* RDI = B + (i+1)*n8 */
    lea     (%rdi,%r10,8), %rdi     /* RDI = B_ptr = B + (i+1)*n8 + j_base*8 */

.L_vec_k_loop:
    /* Broadcast A[k][i] to YMM2 */
    vbroadcastsd    (%rsi), %ymm2
    /* Load B[k][j_base..j_base+3] to YMM3 */
    vmovupd (%rdi), %ymm3
    /* YMM1 = YMM1 + YMM2 * YMM3 */
    vfmadd231pd     %ymm3, %ymm2, %ymm1
    /* Increment pointers */
    add     %r8, %rsi               /* A_ptr += m8 */
    add     %r9, %rdi               /* B_ptr += n8 */
    dec     %r11
    jne     .L_vec_k_loop

.L_vec_no_k_loop:
    /* Multiply accumulator by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result to B[i][j_base..j_base+3] */
    vmovupd %ymm1, (%rdx,%r10,8)

    /* Next column block: j_base += 4 */
    add     $4, %r10
    jmp     .L_vec_col_loop

.L_vec_col_done:
    /* Scalar remainder loop: j_base from n_full to n-1 */
    mov     %r11, %r10              /* R10 = j_base = n_full */
    /* Note: R11 holds n_full, which we can reuse as start value */

.L_scalar_col_loop:
    cmp     %r13, %r10              /* Compare j_base with n */
    jge     .L_scalar_col_done

    /* Load B[i][j_base] into XMM1 */
    vmovsd  (%rdx,%r10,8), %xmm1

    /* Compute count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                    /* RAX = m - i - 1 */
    test    %rax, %rax
    jle     .L_scalar_no_k_loop

    /* Initialize pointers for scalar k-loop */
    lea     (%rcx,%r8), %rsi        /* RSI = A_ptr = A + (i+1)*m + i */
    lea     (%rdx,%r9), %rdi        /* RDI = B + (i+1)*n8 */
    lea     (%rdi,%r10,8), %rdi     /* RDI = B_ptr = B + (i+1)*n8 + j_base*8 */
    mov     %rax, %r11              /* R11 = count */

.L_scalar_k_loop:
    vmovsd  (%rsi), %xmm2           /* XMM2 = A[k][i] */
    vmovsd  (%rdi), %xmm3           /* XMM3 = B[k][j_base] */
    vmulsd  %xmm3, %xmm2, %xmm2     /* XMM2 = A[k][i] * B[k][j_base] */
    vaddsd  %xmm2, %xmm1, %xmm1     /* XMM1 += XMM2 */
    add     %r8, %rsi               /* A_ptr += m8 */
    add     %r9, %rdi               /* B_ptr += n8 */
    dec     %r11
    jne     .L_scalar_k_loop

.L_scalar_no_k_loop:
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* Store result */
    vmovsd  %xmm1, (%rdx,%r10,8)

    /* Next column */
    inc     %r10
    jmp     .L_scalar_col_loop

.L_scalar_col_done:
    /* Next row i */
    inc     %rbx
    jmp     .L_outer_loop

.L_outer_done:
    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size trmm, .-trmm
