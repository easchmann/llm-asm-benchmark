/* mm3.S - AT&T syntax, x86-64, System V */
    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* Prologue */
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $80, %rsp

    /* Save runtime arguments */
    movq %rdi, %rbx          /* ni */
    movq %rsi, %r12          /* nj */
    movq %rdx, %r13          /* nk */
    movq %rcx, %r14          /* nl */
    movq %r8,  %r15          /* nm */
    movq %r9,  -8(%rbp)      /* E */

    /* Stack arguments */
    movq 16(%rbp), %rax
    movq %rax, -16(%rbp)     /* A */
    movq 24(%rbp), %rax
    movq %rax, -24(%rbp)     /* B */
    movq 32(%rbp), %rax
    movq %rax, -32(%rbp)     /* F */
    movq 40(%rbp), %rax
    movq %rax, -40(%rbp)     /* C */
    movq 48(%rbp), %rax
    movq %rax, -48(%rbp)     /* D */
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)     /* G */

    /* ===================== E = A * B ===================== */
    xorq %r8, %r8            /* i = 0 */
.L1_i:
    cmpq %rbx, %r8
    jge  .L1_i_done

    /* A_row = A + i*nk */
    movq -16(%rbp), %rax
    movq %r13, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -64(%rbp)     /* store A_row */

    /* E_row = E + i*nj */
    movq -8(%rbp), %rax
    movq %r12, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -72(%rbp)     /* store E_row */

    xorq %r9, %r9            /* j = 0 */

    /* vector block of 4 columns */
.L1_j_vec:
    leaq 4(%r9), %r10
    cmpq %r12, %r10
    jg   .L1_j_rem

    vpxor %ymm0, %ymm0, %ymm0   /* sum = 0 */
    xorq %r10, %r10             /* k = 0 */
.L1_k_vec:
    cmpq %r13, %r10
    jge  .L1_k_vec_done

    /* broadcast A[i][k] */
    movq -64(%rbp), %rdx
    vbroadcastsd (%rdx,%r10,8), %ymm1

    /* load B[k][j..j+3] */
    movq -24(%rbp), %rdx
    movq %r12, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    vmovupd (%rdx,%rsi,8), %ymm2

    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r10
    jmp  .L1_k_vec
.L1_k_vec_done:
    /* store 4 results */
    movq -72(%rbp), %rdx
    vmovupd %ymm0, (%rdx,%r9,8)
    addq $4, %r9
    jmp  .L1_j_vec

    /* scalar remainder */
.L1_j_rem:
    cmpq %r12, %r9
    jge  .L1_j_done
.L1_j_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r10, %r10
.L1_k_scalar:
    cmpq %r13, %r10
    jge  .L1_k_scalar_done

    movq -64(%rbp), %rdx
    movq (%rdx,%r10,8), %rax    /* a */
    movq -24(%rbp), %rdx
    movq %r12, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    movq (%rdx,%rsi,8), %rcx    /* b */

    vmovq %rax, %xmm1
    vmovq %rcx, %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r10
    jmp  .L1_k_scalar
.L1_k_scalar_done:
    movq -72(%rbp), %rdx
    vmovsd %xmm0, (%rdx,%r9,8)
    incq %r9
    jmp  .L1_j_rem
.L1_j_done:
    incq %r8
    jmp  .L1_i
.L1_i_done:

    /* ===================== F = C * D ===================== */
    xorq %r8, %r8            /* i = 0  (rows: nj) */
.L2_i:
    cmpq %r12, %r8
    jge  .L2_i_done

    /* C_row = C + i*nm */
    movq -40(%rbp), %rax
    movq %r15, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -64(%rbp)

    /* F_row = F + i*nl */
    movq -32(%rbp), %rax
    movq %r14, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -72(%rbp)

    xorq %r9, %r9            /* j = 0  (columns: nl) */
.L2_j_vec:
    leaq 4(%r9), %r10
    cmpq %r14, %r10
    jg   .L2_j_rem

    vpxor %ymm0, %ymm0, %ymm0
    xorq %r10, %r10
.L2_k_vec:
    cmpq %r15, %r10
    jge  .L2_k_vec_done

    movq -64(%rbp), %rdx
    vbroadcastsd (%rdx,%r10,8), %ymm1

    movq -48(%rbp), %rdx
    movq %r14, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    vmovupd (%rdx,%rsi,8), %ymm2

    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r10
    jmp  .L2_k_vec
.L2_k_vec_done:
    movq -72(%rbp), %rdx
    vmovupd %ymm0, (%rdx,%r9,8)
    addq $4, %r9
    jmp  .L2_j_vec

.L2_j_rem:
    cmpq %r14, %r9
    jge  .L2_j_done
.L2_j_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r10, %r10
.L2_k_scalar:
    cmpq %r15, %r10
    jge  .L2_k_scalar_done

    movq -64(%rbp), %rdx
    movq (%rdx,%r10,8), %rax
    movq -48(%rbp), %rdx
    movq %r14, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    movq (%rdx,%rsi,8), %rcx

    vmovq %rax, %xmm1
    vmovq %rcx, %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r10
    jmp  .L2_k_scalar
.L2_k_scalar_done:
    movq -72(%rbp), %rdx
    vmovsd %xmm0, (%rdx,%r9,8)
    incq %r9
    jmp  .L2_j_rem
.L2_j_done:
    incq %r8
    jmp  .L2_i
.L2_i_done:

    /* ===================== G = E * F ===================== */
    /* E now holds A*B, F holds C*D */
    xorq %r8, %r8            /* i = 0  (rows: ni) */
.L3_i:
    cmpq %rbx, %r8
    jge  .L3_i_done

    /* E_row = E + i*nj   (A of third multiply) */
    movq -8(%rbp), %rax
    movq %r12, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -64(%rbp)

    /* G_row = G + i*nl */
    movq -56(%rbp), %rax
    movq %r14, %r11
    imulq %r8, %r11
    leaq (%rax,%r11,8), %r11
    movq %r11, -72(%rbp)

    xorq %r9, %r9            /* j = 0  (columns: nl) */
.L3_j_vec:
    leaq 4(%r9), %r10
    cmpq %r14, %r10
    jg   .L3_j_rem

    vpxor %ymm0, %ymm0, %ymm0
    xorq %r10, %r10
.L3_k_vec:
    cmpq %r12, %r10
    jge  .L3_k_vec_done

    movq -64(%rbp), %rdx
    vbroadcastsd (%rdx,%r10,8), %ymm1

    movq -32(%rbp), %rdx
    movq %r14, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    vmovupd (%rdx,%rsi,8), %ymm2

    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r10
    jmp  .L3_k_vec
.L3_k_vec_done:
    movq -72(%rbp), %rdx
    vmovupd %ymm0, (%rdx,%r9,8)
    addq $4, %r9
    jmp  .L3_j_vec

.L3_j_rem:
    cmpq %r14, %r9
    jge  .L3_j_done
.L3_j_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r10, %r10
.L3_k_scalar:
    cmpq %r12, %r10
    jge  .L3_k_scalar_done

    movq -64(%rbp), %rdx
    movq (%rdx,%r10,8), %rax
    movq -32(%rbp), %rdx
    movq %r14, %rsi
    imulq %r10, %rsi
    addq %r9,  %rsi
    movq (%rdx,%rsi,8), %rcx

    vmovq %rax, %xmm1
    vmovq %rcx, %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r10
    jmp  .L3_k_scalar
.L3_k_scalar_done:
    movq -72(%rbp), %rdx
    vmovsd %xmm0, (%rdx,%r9,8)
    incq %r9
    jmp  .L3_j_rem
.L3_j_done:
    incq %r8
    jmp  .L3_i
.L3_i_done:

    /* Epilogue */
    vzeroupper
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

    .size mm3, .-mm3
