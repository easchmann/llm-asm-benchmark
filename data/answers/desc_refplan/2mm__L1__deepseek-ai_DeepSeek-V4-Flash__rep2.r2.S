    .globl mm2
    .text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after 6 pushes, offset 56, 64, 72)
    movq 56(%rsp), %r10     # B
    movq 64(%rsp), %r11     # C
    movq 72(%rsp), %r12     # D

    # Save alpha and beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Save tmp and A in callee-saved registers
    movq %r8, %r13          # tmp
    movq %r9, %r14          # A

    # Save dimensions: ni in r15, nj in rbx, nk in rbp, nl in rsi (free after save)
    movq %rdi, %r15         # ni
    movq %rsi, %rbx         # nj
    movq %rdx, %rbp         # nk
    movq %rcx, %rsi         # nl

    # ========== PHASE 1: tmp = alpha * (A * B) ==========
    xorl %edi, %edi         # i = 0

.Lp1_outer:
    cmpq %r15, %rdi
    jge .Lp1_done

    # tmp row ptr = r13 + i*nj*8
    movq %r13, %rax
    movq %rdi, %rcx
    imulq %rbx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax         # rax = &tmp[i][0]

    # A row ptr = r14 + i*nk*8
    movq %r14, %rcx
    movq %rdi, %rdx
    imulq %rbp, %rdx
    shlq $3, %rdx
    addq %rdx, %rcx         # rcx = &A[i][0]

    # Zero tmp row
    xorl %r8d, %r8d         # j = 0
    movq %rbx, %rdx
    andq $-4, %rdx          # rdx = nj & -4

.Lp1_zero_vec:
    cmpq %rdx, %r8
    jae .Lp1_zero_scalar
    vxorpd %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r8,8)
    addq $4, %r8
    jmp .Lp1_zero_vec

.Lp1_zero_scalar:
    cmpq %rbx, %r8
    jae .Lp1_zero_done
    movq $0, (%rax,%r8,8)
    incq %r8
    jmp .Lp1_zero_scalar

.Lp1_zero_done:

    # Loop over k
    xorl %r9d, %r9d         # k = 0

.Lp1_k:
    cmpq %rbp, %r9
    jge .Lp1_next_i

    # s = alpha * A[i][k]
    movsd (%rcx,%r9,8), %xmm2
    mulsd %xmm8, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row = B + k*nj*8
    movq %r10, %rdx
    movq %r9, %r11
    imulq %rbx, %r11
    shlq $3, %r11
    addq %r11, %rdx         # rdx = &B[k][0]

    # Update tmp row
    xorl %r11d, %r11d       # j = 0
    movq %rbx, %r14
    andq $-4, %r14          # r14 = nj & -4

.Lp1_j_vec:
    cmpq %r14, %r11
    jae .Lp1_j_scalar
    vmovupd (%rdx,%r11,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rax,%r11,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax,%r11,8)
    addq $4, %r11
    jmp .Lp1_j_vec

.Lp1_j_scalar:
    cmpq %rbx, %r11
    jae .Lp1_k_done
    movsd (%rdx,%r11,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rax,%r11,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rax,%r11,8)
    incq %r11
    jmp .Lp1_j_scalar

.Lp1_k_done:
    incq %r9
    jmp .Lp1_k

.Lp1_next_i:
    incq %rdi
    jmp .Lp1_outer

.Lp1_done:

    # ========== PHASE 2: D = beta * D + tmp * C ==========
    # Broadcast beta
    vbroadcastsd %xmm9, %ymm3

    xorl %edi, %edi         # i = 0

.Lp2_outer:
    cmpq %r15, %rdi
    jge .Lp2_done

    # D row ptr = D + i*nl*8
    movq %r12, %rax
    movq %rdi, %rcx
    imulq %rsi, %rcx
    shlq $3, %rcx
    addq %rcx, %rax         # rax = &D[i][0]

    # Scale D row by beta
    xorl %r8d, %r8d         # l = 0
    movq %rsi, %rdx
    andq $-4, %rdx          # rdx = nl & -4

.Lp2_scale_vec:
    cmpq %rdx, %r8
    jae .Lp2_scale_scalar
    vmovupd (%rax,%r8,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r8,8)
    addq $4, %r8
    jmp .Lp2_scale_vec

.Lp2_scale_scalar:
    cmpq %rsi, %r8
    jae .Lp2_scale_done
    movsd (%rax,%r8,8), %xmm4
    mulsd %xmm9, %xmm4
    movsd %xmm4, (%rax,%r8,8)
    incq %r8
    jmp .Lp2_scale_scalar

.Lp2_scale_done:

    # tmp row ptr = tmp + i*nj*8
    movq %r13, %rdx
    movq %rdi, %r9
    imulq %rbx, %r9
    shlq $3, %r9
    addq %r9, %rdx          # rdx = &tmp[i][0]

    # Loop over j
    xorl %r14d, %r14d       # j = 0

.Lp2_j:
    cmpq %rbx, %r14
    jge .Lp2_next_i

    # broadcast tmp[i][j]
    movsd (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row = C + j*nl*8
    movq %r11, %rdi
    movq %r14, %r9
    imulq %rsi, %r9
    shlq $3, %r9
    addq %r9, %rdi          # rdi = &C[j][0]

    # Update D row
    xorl %r8d, %r8d         # l = 0
    movq %rsi, %r9
    andq $-4, %r9           # r9 = nl & -4

.Lp2_l_vec:
    cmpq %r9, %r8
    jae .Lp2_l_scalar
    vmovupd (%rdi,%r8,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%rax,%r8,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax,%r8,8)
    addq $4, %r8
    jmp .Lp2_l_vec

.Lp2_l_scalar:
    cmpq %rsi, %r8
    jae .Lp2_l_done
    movsd (%rdi,%r8,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rax,%r8,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rax,%r8,8)
    incq %r8
    jmp .Lp2_l_scalar

.Lp2_l_done:
    incq %r14
    jmp .Lp2_j

.Lp2_next_i:
    incq %rdi
    jmp .Lp2_outer

.Lp2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
