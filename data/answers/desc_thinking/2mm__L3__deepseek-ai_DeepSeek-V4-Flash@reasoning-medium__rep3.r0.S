    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Reserve stack for local data (alpha, beta)
    subq $48, %rsp
    # 0(%rsp) = alpha
    # 8(%rsp) = beta

    # Save floating point arguments
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Move integer arguments to callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl

    # Move pointer arguments
    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A

    # Load B, C, D from stack (original stack positions)
    movq 8(%rsp), %r8        # B   (after sub $48, offsets shift)
    movq 16(%rsp), %r9       # C
    movq 24(%rsp), %r10      # D

    # ------------------------------------------------------------
    # Part 1: tmp = A * B   (ni x nj)
    # ------------------------------------------------------------
    xorq %rcx, %rcx          # i = 0
.L_i_loop1:
    cmpq %r12, %rcx
    jge .L_i_loop1_end

    # A_row = A + i*nk*8
    movq %rcx, %rax
    imulq %r14, %rax         # i*nk
    leaq (%rbp,%rax,8), %r11

    # tmp_row = tmp + i*nj*8
    movq %rcx, %rax
    imulq %r13, %rax         # i*nj
    leaq (%rbx,%rax,8), %rsi

    xorq %rdx, %rdx          # j = 0

    # Vectorised 4 columns at a time
.L_j_vec1:
    leaq 4(%rdx), %rax
    cmpq %r13, %rax
    jg .L_j_scalar_start1

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorq %rdi, %rdi              # k = 0
.L_k_vec1:
    cmpq %r14, %rdi
    jge .L_k_vec1_end

    # load A[i,k] and broadcast
    movsd (%r11,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # load B[k,j..j+3]
    movq %rdi, %rax
    imulq %r13, %rax         # k*nj
    addq %rdx, %rax          # + j
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm2

    # sum = sum + A[i,k] * B[k,j]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rdi
    jmp .L_k_vec1
.L_k_vec1_end:
    # store result for 4 j's
    movq %rdx, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rsi,%rax)
    addq $4, %rdx
    jmp .L_j_vec1

    # Scalar remainder for last j's
.L_j_scalar_start1:
.L_j_scalar1:
    cmpq %r13, %rdx
    jge .L_j_scalar1_end

    xorpd %xmm3, %xmm3       # sum = 0
    xorq %rdi, %rdi          # k = 0
.L_k_scalar1:
    cmpq %r14, %rdi
    jge .L_k_scalar1_end
    movsd (%r11,%rdi,8), %xmm1
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    incq %rdi
    jmp .L_k_scalar1
.L_k_scalar1_end:
    movq %rdx, %rax
    shlq $3, %rax
    movsd %xmm3, (%rsi,%rax)
    incq %rdx
    jmp .L_j_scalar1
.L_j_scalar1_end:

    incq %rcx
    jmp .L_i_loop1
.L_i_loop1_end:

    # ------------------------------------------------------------
    # Scale tmp by alpha: tmp = alpha * tmp
    # ------------------------------------------------------------
    movq %r12, %rax
    imulq %r13, %rax         # total = ni*nj
    testq %rax, %rax
    je .L_scale_end

    xorq %rcx, %rcx          # index = 0
.L_scale_vec:
    leaq 4(%rcx), %rdx
    cmpq %rax, %rdx
    jg .L_scale_scalar
    vmovupd (%rbx,%rcx,8), %ymm0
    vbroadcastsd 0(%rsp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .L_scale_vec
.L_scale_scalar:
    cmpq %rax, %rcx
    jge .L_scale_end
    movsd (%rbx,%rcx,8), %xmm0
    mulsd 0(%rsp), %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp .L_scale_scalar
.L_scale_end:

    # ------------------------------------------------------------
    # Part 2: D = beta * D + tmp * C   (ni x nl)
    # ------------------------------------------------------------
    xorq %rcx, %rcx          # i = 0
.L_i_loop2:
    cmpq %r12, %rcx
    jge .L_i_loop2_end

    # tmp_row = tmp + i*nj*8
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rsi

    # D_row = D + i*nl*8
    movq %rcx, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %rdi

    xorq %rdx, %rdx          # l = 0

    # Vectorised 4 columns at a time
.L_l_vec2:
    leaq 4(%rdx), %rax
    cmpq %r15, %rax
    jg .L_l_scalar_start2

    vxorpd %ymm0, %ymm0, %ymm0   # result = 0
    xorq %r11, %r11              # j = 0
.L_j_vec2:
    cmpq %r13, %r11
    jge .L_j_vec2_end

    # load tmp[i][j] and broadcast
    movsd (%rsi,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # load C[j][l..l+3]
    movq %r11, %rax
    imulq %r15, %rax         # j*nl
    addq %rdx, %rax          # + l
    shlq $3, %rax
    vmovupd (%r9,%rax), %ymm2

    # result += tmp[i][j] * C[j][l]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %r11
    jmp .L_j_vec2
.L_j_vec2_end:

    # D = beta * D + result
    vbroadcastsd 8(%rsp), %ymm3   # beta
    movq %rdx, %rax
    shlq $3, %rax
    vmovupd (%rdi,%rax), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)

    addq $4, %rdx
    jmp .L_l_vec2

    # Scalar remainder
.L_l_scalar_start2:
.L_l_scalar2:
    cmpq %r15, %rdx
    jge .L_l_scalar2_end

    xorpd %xmm3, %xmm3       # sum = 0
    xorq %r11, %r11          # j = 0
.L_j_scalar2:
    cmpq %r13, %r11
    jge .L_j_scalar2_end
    movsd (%rsi,%r11,8), %xmm1
    movq %r11, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r9,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    incq %r11
    jmp .L_j_scalar2
.L_j_scalar2_end:
    # D[i][l] = beta * D[i][l] + sum
    movq %rdx, %rax
    shlq $3, %rax
    movsd (%rdi,%rax), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%rax)

    incq %rdx
    jmp .L_l_scalar2
.L_l_scalar2_end:

    incq %rcx
    jmp .L_i_loop2
.L_i_loop2_end:

    # Epilogue: restore stack and registers
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
