.text
.globl mm2
.type mm2,@function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %r15           # tmp

    # Store pointers and scalars
    vmovsd %xmm0, -8(%rbp)   # alpha
    vmovsd %xmm1, -16(%rbp)  # beta

    movq %r9, -32(%rbp)      # A_base
    movq 16(%rbp), %rax
    movq %rax, -40(%rbp)     # B_base
    movq 24(%rbp), %rax
    movq %rax, -48(%rbp)     # C_base
    movq 32(%rbp), %rax
    movq %rax, -56(%rbp)     # D_base

    #---------------------------------------------------------------
    # 1. Zero tmp (size ni*nj)
    movq %rbx, %rax
    imulq %r12, %rax         # rax = ni * nj
    movq %r15, %rsi          # ptr to tmp
    movq %rax, %rcx          # count
    andq $-4, %rcx           # number of full 4-element chunks
    je .Lzero_tail

.Lzero_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    subq $4, %rcx
    jnz .Lzero_vec

.Lzero_tail:
    movq %rax, %rcx
    andq $3, %rcx            # remainder
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero_tail_loop:
    testq %rcx, %rcx
    jz .Lzero_done
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rcx
    jmp .Lzero_tail_loop
.Lzero_done:

    #---------------------------------------------------------------
    # 2. tmp = alpha * A * B
    movq $0, %rcx            # i = 0
.L_i_loop:
    cmpq %rbx, %rcx
    jge .L_i_done

    # A_row = A_base + i*nk
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq -32(%rbp), %rax
    movq %rax, %rdi          # A_row

    # tmp_row = tmp_base + i*nj
    movq %rcx, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %rsi          # tmp_row

    movq $0, %r10            # k = 0
.L_k_loop:
    cmpq %r13, %r10
    jge .L_k_done

    # a = alpha * A[i][k]
    movsd (%rdi,%r10,8), %xmm1
    vmovsd -8(%rbp), %xmm0
    vmulsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, -24(%rbp)
    vbroadcastsd -24(%rbp), %ymm2

    # B_row = B_base + k*nj
    movq %r10, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq -40(%rbp), %rax
    movq %rax, %rdx          # B_row

    movq $0, %r11            # j = 0
.L_j_loop:
    cmpq %r12, %r11
    jge .L_j_done

    # if remaining >= 4
    movq %r12, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .L_j_scalar

    vmovupd (%rsi,%r11,8), %ymm0
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rsi,%r11,8)
    addq $4, %r11
    jmp .L_j_loop

.L_j_scalar:
    movsd -24(%rbp), %xmm0   # a
.L_j_scalar_loop:
    cmpq %r12, %r11
    jge .L_j_done
    movsd (%rsi,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm1
    movsd %xmm1, (%rsi,%r11,8)
    incq %r11
    jmp .L_j_scalar_loop

.L_j_done:
    incq %r10
    jmp .L_k_loop

.L_k_done:
    incq %rcx
    jmp .L_i_loop
.L_i_done:

    #---------------------------------------------------------------
    # 3. D = beta * D
    vbroadcastsd -16(%rbp), %ymm1   # beta vector
    movq $0, %rcx            # i = 0
.L_scale_i:
    cmpq %rbx, %rcx
    jge .L_scale_done

    # D_row = D_base + i*nl
    movq %rcx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq -56(%rbp), %rax
    movq %rax, %rsi          # D_row

    movq $0, %r10            # l = 0
.L_scale_l:
    cmpq %r14, %r10
    jge .L_scale_next_i

    movq %r14, %rax
    subq %r10, %rax
    cmpq $4, %rax
    jl .L_scale_scalar

    vmovupd (%rsi,%r10,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r10,8)
    addq $4, %r10
    jmp .L_scale_l

.L_scale_scalar:
    movsd -16(%rbp), %xmm0   # beta
.L_scale_scalar_loop:
    cmpq %r14, %r10
    jge .L_scale_next_i
    movsd (%rsi,%r10,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    movsd %xmm2, (%rsi,%r10,8)
    incq %r10
    jmp .L_scale_scalar_loop

.L_scale_next_i:
    incq %rcx
    jmp .L_scale_i
.L_scale_done:

    #---------------------------------------------------------------
    # 4. D = D + tmp * C
    movq $0, %rcx            # i = 0
.L_d_i:
    cmpq %rbx, %rcx
    jge .L_done

    # tmp_row = tmp_base + i*nj
    movq %rcx, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %rsi          # tmp_row

    # D_row = D_base + i*nl
    movq %rcx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq -56(%rbp), %rax
    movq %rax, %rdx          # D_row

    movq $0, %r10            # j = 0
.L_d_j:
    cmpq %r12, %r10
    jge .L_d_next_i

    # t = tmp[i][j]
    movsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, -24(%rbp)   # store t for broadcasting

    # C_row = C_base + j*nl
    movq %r10, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq -48(%rbp), %rax
    movq %rax, %rdi          # C_row

    movq $0, %r11            # l = 0
.L_d_l:
    cmpq %r14, %r11
    jge .L_d_next_j

    movq %r14, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .L_d_l_scalar

    vmovupd (%rdx,%r11,8), %ymm1   # D
    vmovupd (%rdi,%r11,8), %ymm2   # C
    vbroadcastsd -24(%rbp), %ymm3  # t
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    addq $4, %r11
    jmp .L_d_l

.L_d_l_scalar:
    movsd -24(%rbp), %xmm0   # t
.L_d_l_scalar_loop:
    cmpq %r14, %r11
    jge .L_d_next_j
    movsd (%rdx,%r11,8), %xmm1
    movsd (%rdi,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm1
    movsd %xmm1, (%rdx,%r11,8)
    incq %r11
    jmp .L_d_l_scalar_loop

.L_d_next_j:
    incq %r10
    jmp .L_d_j
.L_d_next_i:
    incq %rcx
    jmp .L_d_i
.L_done:

    vzeroupper

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
