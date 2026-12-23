/* mm2: combined matrix multiplication and scaling */
.globl mm2
.type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save dimensions */
    movq %rdi, %r12        /* ni */
    movq %rsi, %r13        /* nj */
    movq %rdx, %r14        /* nk */
    movq %rcx, %r15        /* nl */

    /* Preserve alpha and beta */
    vmovapd %xmm0, %xmm8   /* alpha */
    vmovapd %xmm1, %xmm9   /* beta */

    /* Load matrix pointers from stack */
    movq 56(%rsp), %rbx    /* B */
    movq 64(%rsp), %rbp    /* C */
    movq 72(%rsp), %r10    /* D */

    /* -------------------------------------------------
       Part 1: tmp = alpha * A * B
       tmp is ni×nj, A is ni×nk, B is nk×nj
       ------------------------------------------------- */
    xorq %r11, %r11        /* i = 0 */
.L1_i_loop:
    cmpq %r12, %r11
    jge .L1_i_done

    /* A_row = A + i * nk */
    movq %r11, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %rsi

    /* tmp_row = tmp + i * nj */
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rdi

    /* j = 0 */
    xorl %edx, %edx
    cmpq $4, %r13
    jl .L1_j_scalar

.L1_j_vec_loop:
    /* Check if j+4 <= nj */
    leaq 4(%rdx), %rax
    cmpq %r13, %rax
    jg .L1_j_scalar

    /* accumulator = 0 */
    vxorpd %ymm1, %ymm1, %ymm1

    /* k = 0 */
    xorl %ecx, %ecx
.L1_k_vec:
    cmpq %r14, %rcx
    jge .L1_k_vec_done

    /* factor = alpha * A[i][k] */
    vmovsd (%rsi,%rcx,8), %xmm3
    vmulsd %xmm8, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* B_vec = B[k][j..j+3] */
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    vmovupd (%rbx,%rax,8), %ymm4

    /* acc += factor * B_vec */
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    incq %rcx
    jmp .L1_k_vec
.L1_k_vec_done:
    vmovupd %ymm1, (%rdi,%rdx,8)
    addq $4, %rdx
    jmp .L1_j_vec_loop

.L1_j_scalar:
    cmpq %r13, %rdx
    jge .L1_j_scalar_done

    /* scalar loop for remainder */
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %ecx, %ecx
.L1_k_scalar:
    cmpq %r14, %rcx
    jge .L1_k_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm3
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    vmovsd (%rbx,%rax,8), %xmm4
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rcx
    jmp .L1_k_scalar
.L1_k_scalar_done:
    vmovsd %xmm1, (%rdi,%rdx,8)
    incq %rdx
    jmp .L1_j_scalar
.L1_j_scalar_done:
    incq %r11
    jmp .L1_i_loop
.L1_i_done:

    /* -------------------------------------------------
       Part 2: D = beta * D + tmp * C
       tmp is ni×nj, C is nj×nl, D is ni×nl
       ------------------------------------------------- */
    xorq %r11, %r11        /* i = 0 */
.L2_i_loop:
    cmpq %r12, %r11
    jge .L2_i_done

    /* tmp_row = tmp + i * nj */
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rsi

    /* D_row = D + i * nl */
    movq %r11, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rdi

    /* j = 0 */
    xorl %edx, %edx
    cmpq $4, %r15
    jl .L2_j_scalar

.L2_j_vec_loop:
    leaq 4(%rdx), %rax
    cmpq %r15, %rax
    jg .L2_j_scalar

    vxorpd %ymm1, %ymm1, %ymm1
    xorl %ecx, %ecx
.L2_k_vec:
    cmpq %r13, %rcx
    jge .L2_k_vec_done

    /* t = tmp[i][k] */
    vmovsd (%rsi,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* C_vec = C[k][j..j+3] */
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    vmovupd (%rbp,%rax,8), %ymm4

    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    incq %rcx
    jmp .L2_k_vec
.L2_k_vec_done:

    /* D_vec = D[i][j..j+3] */
    vmovupd (%rdi,%rdx,8), %ymm4
    /* sum = beta * D_vec + sum */
    vbroadcastsd %xmm9, %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rdx,8)

    addq $4, %rdx
    jmp .L2_j_vec_loop

.L2_j_scalar:
    cmpq %r15, %rdx
    jge .L2_j_scalar_done
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %ecx, %ecx
.L2_k_scalar:
    cmpq %r13, %rcx
    jge .L2_k_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm3
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    vmovsd (%rbp,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rcx
    jmp .L2_k_scalar
.L2_k_scalar_done:
    vmovsd (%rdi,%rdx,8), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%rdx,8)
    incq %rdx
    jmp .L2_j_scalar
.L2_j_scalar_done:
    incq %r11
    jmp .L2_i_loop
.L2_i_done:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
