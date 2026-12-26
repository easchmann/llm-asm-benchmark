.globl mm2
.text

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved regs (system V: rdi, rsi, rdx, rcx, r8, r9 are volatile)
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8, %r14       # tmp
    movq %r9, %r15       # A

    # Load B, C, D from stack (after 6 pushes = 48 bytes)
    movq 56(%rsp), %r10  # B
    movq 64(%rsp), %r11  # C
    movq 72(%rsp), %r12  # D

    # Broadcast beta to ymm3 (will use for scaling D)
    vbroadcastsd %xmm1, %ymm3

    # Phase 1: tmp = alpha * A * B
    # rbx = ni, rbp = nj, r12 = nk, r13 = nl, r14 = tmp, r15 = A, r10 = B, r11 = C, r12 = D
    # We'll use:
    #   i loop  -> rdi (reuse, since ni already in rbx)
    #   tmp row -> r9 (reuse, since A is in r15)
    #   A row   -> r8 (reuse)
    #   k loop  -> rsi (reuse)
    #   B row   -> rdx (reuse)
    #   j loop  -> rax
    #   nj&~3   -> rcx (reuse)

    movq %rbp, %rcx      # rcx = nj
    andq $-4, %rcx       # rcx = nj & ~3

    xorl %edi, %edi      # i = 0
.L1_outer:
    cmpq %rbx, %rdi
    jge .L1_done

    # tmp row = tmp + i*nj
    movq %r14, %r9
    movq %rbp, %rax
    imulq %rdi, %rax
    leaq (%r9,%rax,8), %r9

    # Zero the tmp row
    xorl %eax, %eax
.L1_zero_vec:
    cmpq %rcx, %rax
    jge .L1_zero_tail
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r9,%rax,8)
    addq $4, %rax
    jmp .L1_zero_vec
.L1_zero_tail:
    cmpq %rbp, %rax
    jge .L1_zero_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8)
    incq %rax
    jmp .L1_zero_tail
.L1_zero_done:

    # A row = A + i*nk
    movq %r15, %r8
    movq %r12, %rax
    imulq %rdi, %rax
    leaq (%r8,%rax,8), %r8

    # k loop
    xorl %esi, %esi      # k = 0
.L1_k:
    cmpq %r12, %rsi
    jge .L1_next_i

    # s = alpha * A[i][k]
    movsd (%r8,%rsi,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row = B + k*nj
    movq %r10, %rdx
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%rdx,%rax,8), %rdx

    # j loop
    xorl %eax, %eax
.L1_j_vec:
    cmpq %rcx, %rax
    jge .L1_j_tail
    vmovupd (%r9,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec
.L1_j_tail:
    cmpq %rbp, %rax
    jge .L1_k_inc
    movsd (%r9,%rax,8), %xmm4
    movsd (%rdx,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%rax,8)
    incq %rax
    jmp .L1_j_tail

.L1_k_inc:
    incq %rsi
    jmp .L1_k

.L1_next_i:
    incq %rdi
    jmp .L1_outer

.L1_done:

    # Phase 2: D = beta * D + tmp * C
    # rbx = ni, rbp = nj, r12 = nk, r13 = nl, r14 = tmp, r15 = A, r10 = B, r11 = C, r12 = D
    # Use:
    #   i loop  -> rdi
    #   tmp row -> r9
    #   D row   -> r8
    #   j loop  -> rsi
    #   C row   -> rdx
    #   l loop  -> rax
    #   nl&~3   -> rcx

    movq %r13, %rcx      # rcx = nl
    andq $-4, %rcx       # rcx = nl & ~3

    xorl %edi, %edi      # i = 0
.L2_outer:
    cmpq %rbx, %rdi
    jge .L2_done

    # tmp row = tmp + i*nj
    movq %r14, %r9
    movq %rbp, %rax
    imulq %rdi, %rax
    leaq (%r9,%rax,8), %r9

    # D row = D + i*nl
    movq %r12, %r8
    movq %r13, %rax
    imulq %rdi, %rax
    leaq (%r8,%rax,8), %r8

    # Scale D row by beta
    xorl %eax, %eax
.L2_scale_vec:
    cmpq %rcx, %rax
    jge .L2_scale_tail
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_tail:
    cmpq %r13, %rax
    jge .L2_scale_done
    movsd (%r8,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r8,%rax,8)
    incq %rax
    jmp .L2_scale_tail
.L2_scale_done:

    # j loop
    xorl %esi, %esi      # j = 0
.L2_j:
    cmpq %rbp, %rsi
    jge .L2_next_i

    # broadcast tmp[i][j]
    movsd (%r9,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row = C + j*nl
    movq %r11, %rdx
    movq %r13, %rax
    imulq %rsi, %rax
    leaq (%rdx,%rax,8), %rdx

    # l loop
    xorl %eax, %eax
.L2_l_vec:
    cmpq %rcx, %rax
    jge .L2_l_tail
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_tail:
    cmpq %r13, %rax
    jge .L2_j_inc
    movsd (%r8,%rax,8), %xmm4
    movsd (%rdx,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r8,%rax,8)
    incq %rax
    jmp .L2_l_tail

.L2_j_inc:
    incq %rsi
    jmp .L2_j

.L2_next_i:
    incq %rdi
    jmp .L2_outer

.L2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
