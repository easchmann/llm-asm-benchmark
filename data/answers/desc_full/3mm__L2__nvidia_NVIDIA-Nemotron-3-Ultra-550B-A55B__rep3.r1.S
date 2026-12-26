.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save register arguments into callee-saved registers */
    movq %rdi, %r12       /* ni */
    movq %rsi, %r13       /* nj */
    movq %rdx, %r14       /* nk */
    movq %rcx, %r15       /* nl */
    movq %r8,  %rbx       /* nm */
    movq %r9,  %rbp       /* E */

    /* Load stack arguments (after 6 pushes, offsets are +56, +64, +72, +80, +88, +96) */
    movq 56(%rsp), %rax   /* A */
    movq 64(%rsp), %rcx   /* B */
    movq 72(%rsp), %rdx   /* F */
    movq 80(%rsp), %rsi   /* C */
    movq 88(%rsp), %rdi   /* D */
    movq 96(%rsp), %r8    /* G */

    /* Save C, D, F, G because first kernel clobbers rsi, rdi, rdx, r8 */
    subq $32, %rsp
    movq %rsi, (%rsp)
    movq %rdi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %r8,  24(%rsp)

/* ==================== Kernel 1: E = A * B ==================== */
/* A: %rax (ni x nk), B: %rcx (nk x nj), E: %rbp (ni x nj) */
/* Sizes: ni=%r12, nj=%r13, nk=%r14 */
/* Temporaries: %r8, %r9, %r10, %r11, %rdx, %rsi, %rdi */

    /* stride_B = nj * 8 */
    movq %r13, %rsi
    salq $3, %rsi

    xorq %r9, %r9                 /* i = 0 */
.L_i_loop_E:
    cmpq %r12, %r9
    jge .L_i_done_E

    /* base_A_i = A + i * nk * 8 */
    movq %r9, %r8
    imulq %r14, %r8
    salq $3, %r8
    addq %rax, %r8

    /* base_E_i = E + i * nj * 8 */
    movq %r9, %rdi
    imulq %r13, %rdi
    salq $3, %rdi
    addq %rbp, %rdi

    xorq %r10, %r10               /* j = 0 */
.L_j_vec_loop_E:
    leaq 4(%r10), %r11
    cmpq %r13, %r11
    jg .L_j_scalar_loop_E

    vxorpd %ymm0, %ymm0, %ymm0    /* accumulator = 0 */

    /* ptr_B = B + j*8 */
    leaq (%rcx,%r10,8), %rdx

    xorq %r11, %r11               /* k = 0 */
.L_k_loop_E:
    cmpq %r14, %r11
    jge .L_k_done_E

    vbroadcastsd (%r8,%r11,8), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %rsi, %rdx               /* ptr_B += stride_B */
    incq %r11
    jmp .L_k_loop_E
.L_k_done_E:

    vmovupd %ymm0, (%rdi,%r10,8)  /* store 4 doubles */

    addq $4, %r10
    jmp .L_j_vec_loop_E

.L_j_scalar_loop_E:
    cmpq %r13, %r10
    jge .L_j_done_E

    vxorpd %xmm0, %xmm0, %xmm0
    leaq (%rcx,%r10,8), %rdx
    xorq %r11, %r11
.L_k_scalar_loop_E:
    cmpq %r14, %r11
    jge .L_k_scalar_done_E

    vmovsd (%r8,%r11,8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq %rsi, %rdx
    incq %r11
    jmp .L_k_scalar_loop_E
.L_k_scalar_done_E:

    vmovsd %xmm0, (%rdi,%r10,8)
    incq %r10
    jmp .L_j_scalar_loop_E

.L_j_done_E:
    incq %r9
    jmp .L_i_loop_E
.L_i_done_E:

/* Restore C, D, F, G */
    movq (%rsp), %rsi
    movq 8(%rsp), %rdi
    movq 16(%rsp), %rdx
    movq 24(%rsp), %r8
    addq $32, %rsp

/* ==================== Kernel 2: F = C * D ==================== */
/* C: %rsi (nj x nm), D: %rdi (nm x nl), F: %rdx (nj x nl) */
/* Sizes: nj=%r13, nm=%rbx, nl=%r15 */
/* Need to preserve %r8 (G) and %r12 (ni) -> push them */
    pushq %r8
    pushq %r12

    /* stride_D = nl * 8 */
    movq %r15, %r12
    salq $3, %r12

    xorq %r9, %r9                 /* i = 0 */
.L_i_loop_F:
    cmpq %r13, %r9
    jge .L_i_done_F

    /* base_C_i = C + i * nm * 8 */
    movq %r9, %rax
    imulq %rbx, %rax
    salq $3, %rax
    addq %rsi, %rax

    /* base_F_i = F + i * nl * 8 */
    movq %r9, %rcx
    imulq %r15, %rcx
    salq $3, %rcx
    addq %rdx, %rcx

    xorq %r10, %r10               /* j = 0 */
.L_j_vec_loop_F:
    leaq 4(%r10), %r11
    cmpq %r15, %r11
    jg .L_j_scalar_loop_F

    vxorpd %ymm0, %ymm0, %ymm0

    /* ptr_D = D + j*8 */
    leaq (%rdi,%r10,8), %r8

    xorq %r11, %r11               /* k = 0 */
.L_k_loop_F:
    cmpq %rbx, %r11
    jge .L_k_done_F

    vbroadcastsd (%rax,%r11,8), %ymm1
    vmovupd (%r8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %r12, %r8                /* ptr_D += stride_D */
    incq %r11
    jmp .L_k_loop_F
.L_k_done_F:

    vmovupd %ymm0, (%rcx,%r10,8)

    addq $4, %r10
    jmp .L_j_vec_loop_F

.L_j_scalar_loop_F:
    cmpq %r15, %r10
    jge .L_j_done_F

    vxorpd %xmm0, %xmm0, %xmm0
    leaq (%rdi,%r10,8), %r8
    xorq %r11, %r11
.L_k_scalar_loop_F:
    cmpq %rbx, %r11
    jge .L_k_scalar_done_F

    vmovsd (%rax,%r11,8), %xmm1
    vmovsd (%r8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq %r12, %r8
    incq %r11
    jmp .L_k_scalar_loop_F
.L_k_scalar_done_F:

    vmovsd %xmm0, (%rcx,%r10,8)
    incq %r10
    jmp .L_j_scalar_loop_F

.L_j_done_F:
    incq %r9
    jmp .L_i_loop_F
.L_i_done_F:

    popq %r12
    popq %r8

/* ==================== Kernel 3: G = E * F ==================== */
/* E: %rbp (ni x nj), F: %rdx (nj x nl), G: %r8 (ni x nl) */
/* Sizes: ni=%r12, nj=%r13, nl=%r15 */
/* Temporaries: %rax, %rcx, %rdi, %rsi, %r9, %r10, %r11 */

    /* stride_F = nl * 8 (F has nl columns) */
    movq %r15, %rdi
    salq $3, %rdi

    xorq %r9, %r9                 /* i = 0 */
.L_i_loop_G:
    cmpq %r12, %r9
    jge .L_i_done_G

    /* base_E_i = E + i * nj * 8 */
    movq %r9, %rax
    imulq %r13, %rax
    salq $3, %rax
    addq %rbp, %rax

    /* base_G_i = G + i * nl * 8 */
    movq %r9, %rcx
    imulq %r15, %rcx
    salq $3, %rcx
    addq %r8, %rcx

    xorq %r10, %r10               /* j = 0 */
.L_j_vec_loop_G:
    leaq 4(%r10), %r11
    cmpq %r15, %r11
    jg .L_j_scalar_loop_G

    vxorpd %ymm0, %ymm0, %ymm0

    /* ptr_F = F + j*8 */
    leaq (%rdx,%r10,8), %rsi

    xorq %r11, %r11               /* k = 0 */
.L_k_loop_G:
    cmpq %r13, %r11
    jge .L_k_done_G

    vbroadcastsd (%rax,%r11,8), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq %rdi, %rsi               /* ptr_F += stride_F */
    incq %r11
    jmp .L_k_loop_G
.L_k_done_G:

    vmovupd %ymm0, (%rcx,%r10,8)

    addq $4, %r10
    jmp .L_j_vec_loop_G

.L_j_scalar_loop_G:
    cmpq %r15, %r10
    jge .L_j_done_G

    vxorpd %xmm0, %xmm0, %xmm0
    leaq (%rdx,%r10,8), %rsi
    xorq %r11, %r11
.L_k_scalar_loop_G:
    cmpq %r13, %r11
    jge .L_k_scalar_done_G

    vmovsd (%rax,%r11,8), %xmm1
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq %rdi, %rsi
    incq %r11
    jmp .L_k_scalar_loop_G
.L_k_scalar_done_G:

    vmovsd %xmm0, (%rcx,%r10,8)
    incq %r10
    jmp .L_j_scalar_loop_G

.L_j_done_G:
    incq %r9
    jmp .L_i_loop_G
.L_i_done_G:

/* Epilogue: restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
