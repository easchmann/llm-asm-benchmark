/* mm2 assembly implementation */
.text
.globl mm2

mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    /* Save callee-saved XMM registers */
    vmovapd %xmm12, -48(%rbp)
    vmovapd %xmm13, -64(%rbp)

    /* Store pointers to local stack */
    movq %r8, -8(%rbp)      /* tmp */
    movq %r9, -16(%rbp)     /* A */
    movq 16(%rbp), %rax
    movq %rax, -24(%rbp)    /* B */
    movq 24(%rbp), %rax
    movq %rax, -32(%rbp)    /* C */
    movq 32(%rbp), %rax
    movq %rax, -40(%rbp)    /* D */

    /* Move dimensions to callee-saved registers */
    movq %rdi, %r14         /* ni */
    movq %rsi, %r13         /* nj */
    movq %rdx, %rbx         /* nk */
    movq %rcx, %r12         /* nl */

    /* Load alpha and beta */
    vmovsd -48(%rbp), %xmm12  /* alpha */
    vmovsd -56(%rbp), %xmm13  /* beta */

    /* =============  tmp = alpha * A * B  ============= */
    xorl %r15d, %r15d       /* i = 0 */
.L_i_loop:
    cmpq %r14, %r15
    jge .L_done_i_loop

    /* A_row = A + i*nk */
    movq %r15, %rax
    imulq %rbx, %rax
    movq -16(%rbp), %rsi
    leaq (%rsi,%rax,8), %rsi   /* rsi = A_row */

    /* tmp_row = tmp + i*nj */
    movq %r15, %rax
    imulq %r13, %rax
    movq -8(%rbp), %rdi
    leaq (%rdi,%rax,8), %rdi   /* rdi = tmp_row */

    xorl %ecx, %ecx         /* j = 0 */
.L_j_loop:
    cmpq %r13, %rcx
    jge .L_next_i

    /* Check if j+4 <= nj */
    movq %r13, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .L_scalar_j

    /* Vector 4 j's */
    vxorpd %ymm0, %ymm0, %ymm0
    /* B_row = B + j*8 */
    movq -24(%rbp), %rax
    leaq (%rax,%rcx,8), %rdx
    movq %rsi, %r8              /* A_row pointer */
    xorl %r10d, %r10d           /* k */
.L_k_vec:
    cmpq %rbx, %r10
    jge .L_k_vec_done
    vbroadcastsd (%r8), %ymm1   /* A[i][k] broadcast */
    vmovupd (%rdx), %ymm2       /* B[k][j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    addq $8, %r8
    addq %r13, %rdx             /* next B row */
    incq %r10
    jmp .L_k_vec
.L_k_vec_done:
    vbroadcastsd %xmm12, %ymm4
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L_j_loop

.L_scalar_j:
    /* Scalar j */
    movq %rcx, %r11
.L_scalar_j_loop:
    cmpq %r13, %r11
    jge .L_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    movq %rsi, %r8              /* A_row */
    movq -24(%rbp), %rax
    leaq (%rax,%r11,8), %rdx    /* B_col = B + j*8 */
    xorl %r10d, %r10d           /* k */
.L_k_scalar:
    cmpq %rbx, %r10
    jge .L_k_scalar_done
    movsd (%r8), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    addq $8, %r8
    addq %r13, %rdx
    incq %r10
    jmp .L_k_scalar
.L_k_scalar_done:
    mulsd %xmm12, %xmm0
    movsd %xmm0, (%rdi,%r11,8)
    incq %r11
    jmp .L_scalar_j_loop

.L_next_i:
    incq %r15
    jmp .L_i_loop
.L_done_i_loop:

    /* =============  D = tmp * C + beta * D  ============= */
    xorl %r15d, %r15d       /* i = 0 */
.L_i2_loop:
    cmpq %r14, %r15
    jge .L_done_i2_loop

    /* tmp_row = tmp + i*nj */
    movq %r15, %rax
    imulq %r13, %rax
    movq -8(%rbp), %rsi
    leaq (%rsi,%rax,8), %rsi   /* rsi = tmp_row */

    /* D_row = D + i*nl */
    movq %r15, %rax
    imulq %r12, %rax
    movq -40(%rbp), %rdi
    leaq (%rdi,%rax,8), %rdi   /* rdi = D_row */

    xorl %ecx, %ecx         /* l = 0 */
.L_l_loop:
    cmpq %r12, %rcx
    jge .L_next_i2

    /* Check if l+4 <= nl */
    movq %r12, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .L_scalar_l

    /* Vector 4 l's */
    vxorpd %ymm0, %ymm0, %ymm0
    movq -32(%rbp), %rax
    leaq (%rax,%rcx,8), %rdx    /* C_row = C + l*8 */
    xorl %r8d, %r8d            /* j = 0 */
.L_j_vec:
    cmpq %r13, %r8
    jge .L_j_vec_done
    movsd (%rsi,%r8,8), %xmm1   /* tmp[i][j] */
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%rdx), %ymm2       /* C[j][l..l+3] */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    incq %r8
    addq %r12, %rdx             /* next C row */
    jmp .L_j_vec
.L_j_vec_done:
    vbroadcastsd %xmm13, %ymm4
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd %ymm4, %ymm2, %ymm5
    vaddpd %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L_l_loop

.L_scalar_l:
    movq %rcx, %r9
.L_scalar_l_loop:
    cmpq %r12, %r9
    jge .L_next_i2
    vxorpd %xmm0, %xmm0, %xmm0
    movq -32(%rbp), %rax
    leaq (%rax,%r9,8), %rdx      /* C_col */
    movq %rsi, %r11             /* tmp_row copy */
    xorl %r8d, %r8d            /* j = 0 */
.L_j_scalar:
    cmpq %r13, %r8
    jge .L_j_scalar_done
    movsd (%r11), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    addq $8, %r11
    addq %r12, %rdx
    incq %r8
    jmp .L_j_scalar
.L_j_scalar_done:
    movsd (%rdi,%r9,8), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%r9,8)
    incq %r9
    jmp .L_scalar_l_loop

.L_next_i2:
    incq %r15
    jmp .L_i2_loop
.L_done_i2_loop:

    /* Restore callee-saved XMM registers */
    vmovapd -48(%rbp), %xmm12
    vmovapd -64(%rbp), %xmm13

    /* Epilogue */
    vzeroupper
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
