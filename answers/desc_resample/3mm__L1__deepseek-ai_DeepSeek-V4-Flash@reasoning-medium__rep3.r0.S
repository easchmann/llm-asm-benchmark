/* mm3.S - implementation of matrix triple product */
.text
.globl mm3
.type mm3, @function

mm3:
    /* Prologue: save callee-saved registers and set frame pointer */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    /* Store arguments in callee-saved registers */
    mov %rdi, %r12    /* ni */
    mov %rsi, %r13    /* nj */
    mov %rdx, %r14    /* nk */
    mov %rcx, %r15    /* nl */
    mov %r8,  %rbx    /* nm */

    /* Save pointer arguments from stack */
    mov 16(%rbp), %rax
    mov %rax, -8(%rbp)   /* A */
    mov 24(%rbp), %rax
    mov %rax, -16(%rbp)  /* B */
    mov 32(%rbp), %rax
    mov %rax, -24(%rbp)  /* F */
    mov 40(%rbp), %rax
    mov %rax, -32(%rbp)  /* C */
    mov 48(%rbp), %rax
    mov %rax, -40(%rbp)  /* D */
    mov 56(%rbp), %rax
    mov %rax, -48(%rbp)  /* G */
    mov %r9, %rax
    mov %rax, -56(%rbp)  /* E */

    /* ============ Compute E = A * B (ni x nj) ============ */
    /* Loop order i-k-j for cache efficiency */

    xor %r8d, %r8d            /* i = 0 */
.L_E_i_loop:
    cmp %r12, %r8
    jge .L_E_i_done

    /* Compute row pointers */
    mov -8(%rbp), %rax
    mov %r8, %rcx
    imul %r14, %rcx           /* i * nk */
    lea (%rax,%rcx,8), %r11   /* Arow = A + i*nk */

    mov -56(%rbp), %rax
    mov %r8, %rcx
    imul %r13, %rcx           /* i * nj */
    lea (%rax,%rcx,8), %rsi   /* Erow = E + i*nj */

    /* Zero Erow */
    xor %r9d, %r9d            /* j = 0 */
.L_E_zero_j:
    cmp %r13, %r9
    jge .L_E_zero_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rsi,%r9,8)
    inc %r9
    jmp .L_E_zero_j
.L_E_zero_done:

    /* k loop */
    xor %r10d, %r10d          /* k = 0 */
.L_E_k_loop:
    cmp %r14, %r10
    jge .L_E_k_done

    /* Load aik = Arow[k] */
    movsd (%r11,%r10,8), %xmm0

    /* Brow = B + k*nj */
    mov -16(%rbp), %rax
    mov %r10, %rcx
    imul %r13, %rcx
    lea (%rax,%rcx,8), %rdx

    /* j loop */
    xor %r9d, %r9d            /* j = 0 */
.L_E_j_loop:
    cmp %r13, %r9
    jge .L_E_j_done

    movsd (%rdx,%r9,8), %xmm1
    mulsd %xmm0, %xmm1        /* aik * Brow[j] */
    movsd (%rsi,%r9,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi,%r9,8)

    inc %r9
    jmp .L_E_j_loop
.L_E_j_done:

    inc %r10
    jmp .L_E_k_loop
.L_E_k_done:

    inc %r8
    jmp .L_E_i_loop
.L_E_i_done:

    /* ============ Compute F = C * D (nj x nl) ============ */
    /* Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1) */

    xor %r8d, %r8d            /* i = 0 */
.L_F_i_loop:
    cmp %r13, %r8             /* nj */
    jge .L_F_i_done

    /* Crow = C + i*nm */
    mov -32(%rbp), %rax
    mov %r8, %rcx
    imul %rbx, %rcx           /* i * nm */
    lea (%rax,%rcx,8), %r11

    /* Frow = F + i*nl */
    mov -24(%rbp), %rax
    mov %r8, %rcx
    imul %r15, %rcx           /* i * nl */
    lea (%rax,%rcx,8), %rsi

    /* Zero Frow */
    xor %r9d, %r9d            /* j = 0 */
.L_F_zero_j:
    cmp %r15, %r9
    jge .L_F_zero_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rsi,%r9,8)
    inc %r9
    jmp .L_F_zero_j
.L_F_zero_done:

    /* k loop */
    xor %r10d, %r10d          /* k = 0 */
.L_F_k_loop:
    cmp %rbx, %r10
    jge .L_F_k_done

    /* cik = Crow[k] */
    movsd (%r11,%r10,8), %xmm0

    /* Drow = D + k*nl */
    mov -40(%rbp), %rax
    mov %r10, %rcx
    imul %r15, %rcx
    lea (%rax,%rcx,8), %rdx

    /* j loop */
    xor %r9d, %r9d            /* j = 0 */
.L_F_j_loop:
    cmp %r15, %r9
    jge .L_F_j_done

    movsd (%rdx,%r9,8), %xmm1
    mulsd %xmm0, %xmm1        /* cik * Drow[j] */
    movsd (%rsi,%r9,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi,%r9,8)

    inc %r9
    jmp .L_F_j_loop
.L_F_j_done:

    inc %r10
    jmp .L_F_k_loop
.L_F_k_done:

    inc %r8
    jmp .L_F_i_loop
.L_F_i_done:

    /* ============ Compute G = E * F (ni x nl) ============ */
    /* Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1) */

    xor %r8d, %r8d            /* i = 0 */
.L_G_i_loop:
    cmp %r12, %r8
    jge .L_G_i_done

    /* Erow = E + i*nj */
    mov -56(%rbp), %rax
    mov %r8, %rcx
    imul %r13, %rcx           /* i * nj */
    lea (%rax,%rcx,8), %r11

    /* Grow = G + i*nl */
    mov -48(%rbp), %rax
    mov %r8, %rcx
    imul %r15, %rcx           /* i * nl */
    lea (%rax,%rcx,8), %rsi

    /* Zero Grow */
    xor %r9d, %r9d            /* j = 0 */
.L_G_zero_j:
    cmp %r15, %r9
    jge .L_G_zero_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rsi,%r9,8)
    inc %r9
    jmp .L_G_zero_j
.L_G_zero_done:

    /* k loop */
    xor %r10d, %r10d          /* k = 0 */
.L_G_k_loop:
    cmp %r13, %r10
    jge .L_G_k_done

    /* eik = Erow[k] */
    movsd (%r11,%r10,8), %xmm0

    /* Frow = F + k*nl */
    mov -24(%rbp), %rax
    mov %r10, %rcx
    imul %r15, %rcx
    lea (%rax,%rcx,8), %rdx

    /* j loop */
    xor %r9d, %r9d            /* j = 0 */
.L_G_j_loop:
    cmp %r15, %r9
    jge .L_G_j_done

    movsd (%rdx,%r9,8), %xmm1
    mulsd %xmm0, %xmm1        /* eik * Frow[j] */
    movsd (%rsi,%r9,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi,%r9,8)

    inc %r9
    jmp .L_G_j_loop
.L_G_j_done:

    inc %r10
    jmp .L_G_k_loop
.L_G_k_done:

    inc %r8
    jmp .L_G_i_loop
.L_G_i_done:

    /* Epilogue */
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
