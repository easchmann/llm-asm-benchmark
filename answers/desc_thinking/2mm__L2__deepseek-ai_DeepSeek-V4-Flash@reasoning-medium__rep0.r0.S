.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # load sizes
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl

    # keep alpha and beta in xmm2, xmm3
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3

    # save pointers to local stack slots
    movq 16(%rbp), %rax      # tmp
    movq %rax, -8(%rbp)
    movq 24(%rbp), %rax      # A
    movq %rax, -16(%rbp)
    movq 32(%rbp), %rax      # B
    movq %rax, -24(%rbp)
    movq 40(%rbp), %rax      # C
    movq %rax, -32(%rbp)
    movq 48(%rbp), %rax      # D
    movq %rax, -40(%rbp)

    # ------------------------------------------------------------
    #  tmp = alpha * A * B
    #  tmp is ni x nj
    # ------------------------------------------------------------
    xorl %r8d, %r8d          # i = 0
.L_tmp_i_loop:
    cmpq %rbx, %r8
    jge .L_tmp_done

    # A_row = A + i*nk
    movq -16(%rbp), %rax
    movq %r8, %r11
    imulq %r13, %r11
    leaq (%rax,%r11,8), %r15

    # tmp_row = tmp + i*nj
    movq -8(%rbp), %rax
    movq %r8, %r11
    imulq %r12, %r11
    leaq (%rax,%r11,8), %r10

    # number of 4-element blocks in nj
    movq %r12, %r9
    shrq $2, %r9
    testq %r9, %r9
    jz .L_tmp_no_blocks

    xorl %r11d, %r11d        # jblk = 0
.L_tmp_block_loop:
    vpxor %ymm5, %ymm5, %ymm5  # acc = 0
    xorl %edi, %edi          # k = 0
.L_tmp_k_loop:
    # a = alpha * A_row[k]
    movsd (%r15,%rdi,8), %xmm0
    mulsd %xmm2, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # load B[k][jblk*4 .. jblk*4+3]
    movq -24(%rbp), %rcx
    movq %rdi, %rsi
    imulq %r12, %rsi
    movq %r11, %rax
    shlq $2, %rax
    addq %rax, %rsi
    shlq $3, %rsi
    vmovupd (%rcx,%rsi), %ymm1

    # acc += a * B[k][j...]
    vmulpd %ymm0, %ymm1, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5

    incq %rdi
    cmpq %r13, %rdi
    jl .L_tmp_k_loop

    # store block to tmp_row[jblk*4 ..]
    movq %r11, %rax
    shlq $2, %rax
    shlq $3, %rax
    vmovupd %ymm5, (%r10,%rax)

    incq %r11
    cmpq %r9, %r11
    jl .L_tmp_block_loop

.L_tmp_no_blocks:
    # remainder columns of tmp
    movq %r9, %r11
    shlq $2, %r11            # j = block_count*4
    cmpq %r12, %r11
    jge .L_tmp_remainder_done

.L_tmp_remainder_col:
    xorpd %xmm4, %xmm4       # acc = 0
    xorl %edi, %edi          # k = 0
.L_tmp_remainder_k:
    movsd (%r15,%rdi,8), %xmm0
    mulsd %xmm2, %xmm0       # a
    movq -24(%rbp), %rcx
    movq %rdi, %rsi
    imulq %r12, %rsi
    addq %r11, %rsi
    movsd (%rcx,%rsi,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm4
    incq %rdi
    cmpq %r13, %rdi
    jl .L_tmp_remainder_k

    movq %r11, %rax
    shlq $3, %rax
    movsd %xmm4, (%r10,%rax)

    incq %r11
    cmpq %r12, %r11
    jl .L_tmp_remainder_col

.L_tmp_remainder_done:
    incq %r8
    jmp .L_tmp_i_loop
.L_tmp_done:

    # ------------------------------------------------------------
    #  D = tmp * C + beta * D
    # ------------------------------------------------------------
    xorl %r8d, %r8d          # i = 0
.L_D_i_loop:
    cmpq %rbx, %r8
    jge .L_D_done

    # D_row = D + i*nl
    movq -40(%rbp), %rax
    movq %r8, %r11
    imulq %r14, %r11
    leaq (%rax,%r11,8), %r15

    # tmp_row = tmp + i*nj
    movq -8(%rbp), %rax
    movq %r8, %r11
    imulq %r12, %r11
    leaq (%rax,%r11,8), %r10

    # number of 4-element blocks in nl
    movq %r14, %r9
    shrq $2, %r9
    testq %r9, %r9
    jz .L_D_no_blocks

    xorl %r11d, %r11d        # lb = 0
.L_D_block_loop:
    # acc = beta * D[i][lb*4 ..]
    movq %r11, %rax
    shlq $2, %rax
    shlq $3, %rax
    vmovupd (%r15,%rax), %ymm5
    vbroadcastsd %xmm3, %ymm0
    vmulpd %ymm0, %ymm5, %ymm5

    xorl %edi, %edi          # j = 0
.L_D_inner_j:
    # t = tmp[i][j]
    movsd (%r10,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # load C[j][lb*4 ..]
    movq -32(%rbp), %rcx
    movq %rdi, %rsi
    imulq %r14, %rsi
    movq %r11, %rax
    shlq $2, %rax
    addq %rax, %rsi
    shlq $3, %rsi
    vmovupd (%rcx,%rsi), %ymm2

    # acc += t * C[j][...]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5

    incq %rdi
    cmpq %r12, %rdi
    jl .L_D_inner_j

    # store acc to D_row[lb*4 ..]
    movq %r11, %rax
    shlq $2, %rax
    shlq $3, %rax
    vmovupd %ymm5, (%r15,%rax)

    incq %r11
    cmpq %r9, %r11
    jl .L_D_block_loop

.L_D_no_blocks:
    # remainder columns of D
    movq %r9, %r11
    shlq $2, %r11            # l = block_count*4
    cmpq %r14, %r11
    jge .L_D_remainder_done

.L_D_remainder_col:
    # acc = beta * D[i][l]
    movq %r11, %rax
    shlq $3, %rax
    movsd (%r15,%rax), %xmm4
    mulsd %xmm3, %xmm4

    xorl %edi, %edi          # j = 0
.L_D_remainder_j:
    movsd (%r10,%rdi,8), %xmm0   # t
    movq -32(%rbp), %rcx
    movq %rdi, %rsi
    imulq %r14, %rsi
    addq %r11, %rsi
    movsd (%rcx,%rsi,8), %xmm1   # C[j][l]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm4
    incq %rdi
    cmpq %r12, %rdi
    jl .L_D_remainder_j

    movq %r11, %rax
    shlq $3, %rax
    movsd %xmm4, (%r15,%rax)

    incq %r11
    cmpq %r14, %r11
    jl .L_D_remainder_col

.L_D_remainder_done:
    incq %r8
    jmp .L_D_i_loop
.L_D_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
