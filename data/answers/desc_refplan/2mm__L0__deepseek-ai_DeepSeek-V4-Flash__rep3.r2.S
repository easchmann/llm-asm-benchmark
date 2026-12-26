    .text
    .globl mm2
mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp        # align stack to 16 bytes

    # Store arguments in callee-saved registers
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8, %r14       # tmp
    movq %r9, %r15       # A

    # Load B, C, D from stack
    # After pushing 6 regs (48 bytes) + 8 bytes sub = 56 bytes
    movq 56(%rsp), %r10  # B
    movq 64(%rsp), %r11  # C
    movq 72(%rsp), %r9   # D (use r9 since A is saved in r15)

    # ---- Phase 1: tmp = alpha * A * B ----

    xorq %rsi, %rsi      # i = 0
phase1_outer:
    cmpq %rbx, %rsi
    jge phase1_done

    # Calculate tmp_row = tmp + i*nj*8
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r14,%rax,8), %r8    # tmp_row

    # Calculate A_row = A + i*nk*8
    movq %r12, %rax
    imulq %rsi, %rax
    leaq (%r15,%rax,8), %rdx   # A_row

    # Zero the tmp row
    movq %rbp, %rcx
    shrq $2, %rcx
    jz phase1_zero_scalar
    vxorpd %ymm4, %ymm4, %ymm4
phase1_zero_vec:
    vmovupd %ymm4, (%r8)
    addq $32, %r8
    decl %ecx
    jnz phase1_zero_vec
phase1_zero_scalar:
    movq %rbp, %rcx
    andq $3, %rcx
    jz phase1_zero_done
phase1_zero_scalar_loop:
    movq $0, (%r8)
    addq $8, %r8
    decq %rcx
    jnz phase1_zero_scalar_loop
phase1_zero_done:

    # Reset tmp_row pointer
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r14,%rax,8), %r8

    # k loop
    xorq %rdi, %rdi      # k = 0
phase1_k_loop:
    cmpq %r12, %rdi
    jge phase1_row_done

    # Load A[i][k]
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm2   # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    # B_row = B + k*nj*8
    movq %rbp, %rax
    imulq %rdi, %rax
    leaq (%r10,%rax,8), %rcx   # B_row

    # Vector part: process 4 j's at a time
    movq %rbp, %rax
    andq $-4, %rax
    jz phase1_scalar

    xorq %r15, %r15      # j = 0 (use r15 as temporary since A not needed here)
phase1_vec:
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%r15,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r15,8)
    addq $4, %r15
    cmpq %rax, %r15
    jl phase1_vec

phase1_scalar:
    movq %rbp, %rax
    andq $3, %rax
    jz phase1_k_done

phase1_scalar_loop:
    movsd (%rcx,%r15,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r8,%r15,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%r15,8)
    incq %r15
    decq %rax
    jnz phase1_scalar_loop

phase1_k_done:
    addq $8, %rdx        # next A element
    incq %rdi
    jmp phase1_k_loop

phase1_row_done:
    incq %rsi
    jmp phase1_outer

phase1_done:

    # ---- Phase 2: D = beta * D + tmp * C ----

    xorq %rsi, %rsi      # i = 0
phase2_outer:
    cmpq %rbx, %rsi
    jge phase2_done

    # D_row = D + i*nl*8
    movq %r13, %rax
    imulq %rsi, %rax
    leaq (%r9,%rax,8), %r8     # D_row

    # tmp_row = tmp + i*nj*8
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r14,%rax,8), %rdx   # tmp_row

    # Scale D_row by beta
    vbroadcastsd %xmm1, %ymm3
    movq %r13, %rcx
    shrq $2, %rcx
    jz phase2_scale_scalar
phase2_scale_vec:
    vmovupd (%r8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    addq $32, %r8
    decl %ecx
    jnz phase2_scale_vec
phase2_scale_scalar:
    movq %r13, %rcx
    andq $3, %rcx
    jz phase2_scale_done
phase2_scale_scalar_loop:
    movsd (%r8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r8)
    addq $8, %r8
    decq %rcx
    jnz phase2_scale_scalar_loop
phase2_scale_done:

    # Reset D_row pointer
    movq %r13, %rax
    imulq %rsi, %rax
    leaq (%r9,%rax,8), %r8

    # j loop
    xorq %rdi, %rdi      # j = 0
phase2_j_loop:
    cmpq %rbp, %rdi
    jge phase2_row_done

    # Broadcast tmp[i][j]
    movsd (%rdx,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl*8
    movq %r13, %rax
    imulq %rdi, %rax
    leaq (%r11,%rax,8), %rcx   # C_row

    # Vector part: process 4 l's at a time
    movq %r13, %rax
    andq $-4, %rax
    jz phase2_scalar

    xorq %r15, %r15      # l = 0
phase2_vec:
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%r15,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r15,8)
    addq $4, %r15
    cmpq %rax, %r15
    jl phase2_vec

phase2_scalar:
    movq %r13, %rax
    andq $3, %rax
    jz phase2_j_done

phase2_scalar_loop:
    movsd (%rcx,%r15,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r8,%r15,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%r15,8)
    incq %r15
    decq %rax
    jnz phase2_scalar_loop

phase2_j_done:
    incq %rdi
    jmp phase2_j_loop

phase2_row_done:
    incq %rsi
    jmp phase2_outer

phase2_done:

    # Restore registers and return
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
