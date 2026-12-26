    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save original parameters
    movq %rdi, %rbx        # rbx = ni
    movq %rsi, %rbp        # rbp = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = nl
    movq %r8, %r14         # r14 = tmp
    movq %r9, %r15         # r15 = A

    # Load B, C, D from stack
    movq 56(%rsp), %r8     # r8 = B
    movq 64(%rsp), %r9     # r9 = C
    movq 72(%rsp), %r10    # r10 = D

    # ---------- Phase 1: tmp = alpha * A * B ----------
    # Compute row strides
    movq %rbp, %rax
    shlq $3, %rax          # nj*8
    movq %rax, %r11        # r11 = nj*8 (stride for tmp and B)

    movq %r12, %rax
    shlq $3, %rax          # nk*8
    movq %rax, %rdx        # rdx = nk*8 (stride for A rows)

    # Vector count for tmp rows: nj & -4
    movq %rbp, %rcx
    andq $-4, %rcx         # rcx = nj & -4

    # Loop i = 0..ni-1
    xorl %edi, %edi        # i = 0

.Lp1_outer:
    cmpq %rbx, %rdi
    jge .Lp1_done

    # tmp_row = r14 + i*nj*8
    movq %rdi, %rax
    imulq %r11, %rax
    addq %r14, %rax
    movq %rax, %rsi        # rsi = tmp_row

    # A_row = r15 + i*nk*8
    movq %rdi, %rax
    imulq %rdx, %rax
    addq %r15, %rax
    movq %rax, %rdx        # rdx = A_row

    # Zero the tmp row (vector + scalar)
    xorl %eax, %eax        # j = 0
    cmpq %rcx, %rax
    jge .Lp1_zero_scalar

.Lp1_zero_vec:
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rax,8)
    vmovupd %ymm4, 32(%rsi,%rax,8)
    addq $8, %rax
    cmpq %rcx, %rax
    jl .Lp1_zero_vec

.Lp1_zero_scalar:
    cmpq %rbp, %rax
    jge .Lp1_zero_done
    vxorpd %xmm4, %xmm4, %xmm4
.Lp1_zero_tail:
    movsd %xmm4, (%rsi,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lp1_zero_tail
.Lp1_zero_done:

    # k = 0, B_row = r8
    xorl %r9d, %r9d        # k = 0
    movq %r8, %r15         # r15 = B row pointer

.Lp1_k_loop:
    cmpq %r12, %r9
    jge .Lp1_next_i

    # s = alpha * A[i][k]
    vmovsd (%rdx,%r9,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4   # ymm4 = s broadcast

    # Vector part: j = 0 .. (nj&-4)-1 step 4
    xorl %eax, %eax
    cmpq %rcx, %rax
    jge .Lp1_k_scalar

.Lp1_k_vec:
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rsi,%rax,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rax,8)
    addq $4, %rax
    cmpq %rcx, %rax
    jl .Lp1_k_vec

.Lp1_k_scalar:
    cmpq %rbp, %rax
    jge .Lp1_k_done

.Lp1_k_tail:
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rsi,%rax,8), %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lp1_k_tail

.Lp1_k_done:
    addq %r11, %r15        # advance B row
    incq %r9
    jmp .Lp1_k_loop

.Lp1_next_i:
    incq %rdi
    jmp .Lp1_outer

.Lp1_done:

    # ---------- Phase 2: D = beta * D + tmp * C ----------
    # Compute nl*8 stride
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %r15        # r15 = nl*8

    # Vector count for D rows: nl & -4
    movq %r13, %rcx
    andq $-4, %rcx         # rcx = nl & -4

    # broadcast beta once
    vbroadcastsd %xmm1, %ymm4

    xorl %edi, %edi        # i = 0

.Lp2_outer:
    cmpq %rbx, %rdi
    jge .Lp2_done

    # tmp_row = r14 + i*nj*8
    movq %rdi, %rax
    imulq %r11, %rax
    addq %r14, %rax
    movq %rax, %rsi        # rsi = tmp_row

    # D_row = r10 + i*nl*8
    movq %rdi, %rax
    imulq %r15, %rax
    addq %r10, %rax
    movq %rax, %rdx        # rdx = D_row

    # Scale D row by beta
    xorl %eax, %eax
    cmpq %rcx, %rax
    jge .Lp2_scale_scalar

.Lp2_scale_vec:
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rax,8)
    vmovupd 32(%rdx,%rax,8), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rdx,%rax,8)
    addq $8, %rax
    cmpq %rcx, %rax
    jl .Lp2_scale_vec

.Lp2_scale_scalar:
    cmpq %r13, %rax
    jge .Lp2_scale_done

.Lp2_scale_tail:
    vmovsd (%rdx,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%rdx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .Lp2_scale_tail

.Lp2_scale_done:

    # j loop 0..nj-1
    xorl %r8d, %r8d        # j = 0

.Lp2_j_loop:
    cmpq %rbp, %r8
    jge .Lp2_next_i

    # broadcast tmp[i][j]
    vmovsd (%rsi,%r8,8), %xmm5
    vbroadcastsd %xmm5, %ymm5   # ymm5 = t

    # C_row = r9 + j * nl*8
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movq %rax, %r12        # r12 = C_row (reuse r12)

    # Vector l loop
    xorl %ecx, %ecx        # l = 0
    movq %r13, %r11
    andq $-4, %r11         # r11 = nl & -4

    cmpq %r11, %rcx
    jge .Lp2_j_scalar

.Lp2_j_vec:
    vmovupd (%r12,%rcx,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd (%rdx,%rcx,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lp2_j_vec

.Lp2_j_scalar:
    cmpq %r13, %rcx
    jge .Lp2_j_done

.Lp2_j_tail:
    vmovsd (%r12,%rcx,8), %xmm6
    vmulsd %xmm5, %xmm6, %xmm6
    vmovsd (%rdx,%rcx,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lp2_j_tail

.Lp2_j_done:
    incq %r8
    jmp .Lp2_j_loop

.Lp2_next_i:
    incq %rdi
    jmp .Lp2_outer

.Lp2_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
