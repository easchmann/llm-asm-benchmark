.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers and set up frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp            /* Space for saving all 12 arguments */

    /* Save integer arguments (first 6 in registers, but we have 5 integers) */
    mov     %rdi, 0(%rsp)        /* ni */
    mov     %rsi, 8(%rsp)        /* nj */
    mov     %rdx, 16(%rsp)       /* nk */
    mov     %rcx, 24(%rsp)       /* nl */
    mov     %r8,  32(%rsp)       /* nm */

    /* Save pointer arguments */
    mov     %r9,  40(%rsp)       /* E */
    mov     16(%rbp), %rax       /* A (7th arg at rbp+16) */
    mov     %rax, 48(%rsp)
    mov     24(%rbp), %rax       /* B */
    mov     %rax, 56(%rsp)
    mov     32(%rbp), %rax       /* F */
    mov     %rax, 64(%rsp)
    mov     40(%rbp), %rax       /* C */
    mov     %rax, 72(%rsp)
    mov     48(%rbp), %rax       /* D */
    mov     %rax, 80(%rsp)
    mov     56(%rbp), %rax       /* G */
    mov     %rax, 88(%rsp)

    /* ================================================================
     * Kernel 1: E = A * B
     *   M = ni, K = nk, N = nj
     *   X = A,  Y = B,  Z = E
     * ================================================================ */
    mov     0(%rsp),  %r13       /* M = ni */
    mov     16(%rsp), %r14       /* K = nk */
    mov     8(%rsp),  %r15       /* N = nj */
    mov     48(%rsp), %r10       /* X = A */
    mov     56(%rsp), %r11       /* Y = B */
    mov     40(%rsp), %r12       /* Z = E */

    /* Compute strides */
    mov     %r14, %r8
    shl     $3, %r8              /* stride_X = K * 8 */
    mov     %r15, %r9
    shl     $3, %r9              /* stride_Y = stride_Z = N * 8 */

    /* Base pointers for current row of X and Z */
    mov     %r10, %rdi           /* base_X_row */
    mov     %r12, %rsi           /* base_Z_row */

    xor     %rax, %rax           /* i = 0 */
.L_mul1_i_loop:
    cmp     %r13, %rax
    jge     .L_mul1_i_done

    xor     %rcx, %rcx           /* j = 0 */
.L_mul1_j_loop_vec:
    cmp     %r15, %rcx
    jge     .L_mul1_j_loop_vec_done
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .L_mul1_j_loop_scalar

    vxorpd  %ymm2, %ymm2, %ymm2  /* accumulator = 0 */

    xor     %rbx, %rbx           /* k = 0 */
    mov     %r11, %rdx           /* base_Y_row = Y */
.L_mul1_k_loop:
    cmp     %r14, %rbx
    jge     .L_mul1_k_loop_done

    vbroadcastsd (%rdi,%rbx,8), %ymm0      /* broadcast X[i,k] */
    vmovupd      (%rdx,%rcx,8), %ymm1      /* load Y[k, j:j+4] */
    vmulpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm0, %ymm2, %ymm2       /* acc += X * Y */

    add     %r9, %rdx           /* base_Y_row += stride_Y */
    inc     %rbx
    jmp     .L_mul1_k_loop
.L_mul1_k_loop_done:

    vmovupd %ymm2, (%rsi,%rcx,8)            /* store Z[i, j:j+4] */

    add     $4, %rcx
    jmp     .L_mul1_j_loop_vec
.L_mul1_j_loop_vec_done:

    /* Scalar remainder for columns not multiple of 4 */
.L_mul1_j_loop_scalar:
    cmp     %r15, %rcx
    jge     .L_mul1_j_loop_done

    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %rbx, %rbx
    mov     %r11, %rdx
.L_mul1_k_loop_scalar:
    cmp     %r14, %rbx
    jge     .L_mul1_k_loop_scalar_done

    vmovsd  (%rdi,%rbx,8), %xmm0
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    add     %r9, %rdx
    inc     %rbx
    jmp     .L_mul1_k_loop_scalar
.L_mul1_k_loop_scalar_done:

    vmovsd  %xmm2, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .L_mul1_j_loop_scalar
.L_mul1_j_loop_done:

    /* Advance to next row */
    add     %r8, %rdi           /* base_X_row += stride_X */
    add     %r9, %rsi           /* base_Z_row += stride_Z */
    inc     %rax
    jmp     .L_mul1_i_loop
.L_mul1_i_done:

    /* ================================================================
     * Kernel 2: F = C * D
     *   M = nj, K = nm, N = nl
     *   X = C,  Y = D,  Z = F
     * ================================================================ */
    mov     8(%rsp),  %r13       /* M = nj */
    mov     32(%rsp), %r14       /* K = nm */
    mov     24(%rsp), %r15       /* N = nl */
    mov     72(%rsp), %r10       /* X = C */
    mov     80(%rsp), %r11       /* Y = D */
    mov     64(%rsp), %r12       /* Z = F */

    mov     %r14, %r8
    shl     $3, %r8
    mov     %r15, %r9
    shl     $3, %r9

    mov     %r10, %rdi
    mov     %r12, %rsi

    xor     %rax, %rax
.L_mul2_i_loop:
    cmp     %r13, %rax
    jge     .L_mul2_i_done

    xor     %rcx, %rcx
.L_mul2_j_loop_vec:
    cmp     %r15, %rcx
    jge     .L_mul2_j_loop_vec_done
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .L_mul2_j_loop_scalar

    vxorpd  %ymm2, %ymm2, %ymm2

    xor     %rbx, %rbx
    mov     %r11, %rdx
.L_mul2_k_loop:
    cmp     %r14, %rbx
    jge     .L_mul2_k_loop_done

    vbroadcastsd (%rdi,%rbx,8), %ymm0
    vmovupd      (%rdx,%rcx,8), %ymm1
    vmulpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm0, %ymm2, %ymm2

    add     %r9, %rdx
    inc     %rbx
    jmp     .L_mul2_k_loop
.L_mul2_k_loop_done:

    vmovupd %ymm2, (%rsi,%rcx,8)

    add     $4, %rcx
    jmp     .L_mul2_j_loop_vec
.L_mul2_j_loop_vec_done:

.L_mul2_j_loop_scalar:
    cmp     %r15, %rcx
    jge     .L_mul2_j_loop_done

    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %rbx, %rbx
    mov     %r11, %rdx
.L_mul2_k_loop_scalar:
    cmp     %r14, %rbx
    jge     .L_mul2_k_loop_scalar_done

    vmovsd  (%rdi,%rbx,8), %xmm0
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    add     %r9, %rdx
    inc     %rbx
    jmp     .L_mul2_k_loop_scalar
.L_mul2_k_loop_scalar_done:

    vmovsd  %xmm2, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .L_mul2_j_loop_scalar
.L_mul2_j_loop_done:

    add     %r8, %rdi
    add     %r9, %rsi
    inc     %rax
    jmp     .L_mul2_i_loop
.L_mul2_i_done:

    /* ================================================================
     * Kernel 3: G = E * F
     *   M = ni, K = nj, N = nl
     *   X = E,  Y = F,  Z = G
     * ================================================================ */
    mov     0(%rsp),  %r13       /* M = ni */
    mov     8(%rsp),  %r14       /* K = nj */
    mov     24(%rsp), %r15       /* N = nl */
    mov     40(%rsp), %r10       /* X = E */
    mov     64(%rsp), %r11       /* Y = F */
    mov     88(%rsp), %r12       /* Z = G */

    mov     %r14, %r8
    shl     $3, %r8
    mov     %r15, %r9
    shl     $3, %r9

    mov     %r10, %rdi
    mov     %r12, %rsi

    xor     %rax, %rax
.L_mul3_i_loop:
    cmp     %r13, %rax
    jge     .L_mul3_i_done

    xor     %rcx, %rcx
.L_mul3_j_loop_vec:
    cmp     %r15, %rcx
    jge     .L_mul3_j_loop_vec_done
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .L_mul3_j_loop_scalar

    vxorpd  %ymm2, %ymm2, %ymm2

    xor     %rbx, %rbx
    mov     %r11, %rdx
.L_mul3_k_loop:
    cmp     %r14, %rbx
    jge     .L_mul3_k_loop_done

    vbroadcastsd (%rdi,%rbx,8), %ymm0
    vmovupd      (%rdx,%rcx,8), %ymm1
    vmulpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm0, %ymm2, %ymm2

    add     %r9, %rdx
    inc     %rbx
    jmp     .L_mul3_k_loop
.L_mul3_k_loop_done:

    vmovupd %ymm2, (%rsi,%rcx,8)

    add     $4, %rcx
    jmp     .L_mul3_j_loop_vec
.L_mul3_j_loop_vec_done:

.L_mul3_j_loop_scalar:
    cmp     %r15, %rcx
    jge     .L_mul3_j_loop_done

    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %rbx, %rbx
    mov     %r11, %rdx
.L_mul3_k_loop_scalar:
    cmp     %r14, %rbx
    jge     .L_mul3_k_loop_scalar_done

    vmovsd  (%rdi,%rbx,8), %xmm0
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    add     %r9, %rdx
    inc     %rbx
    jmp     .L_mul3_k_loop_scalar
.L_mul3_k_loop_scalar_done:

    vmovsd  %xmm2, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .L_mul3_j_loop_scalar
.L_mul3_j_loop_done:

    add     %r8, %rdi
    add     %r9, %rsi
    inc     %rax
    jmp     .L_mul3_i_loop
.L_mul3_i_done:

    /* Epilogue: restore stack and callee-saved registers */
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
