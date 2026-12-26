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
    subq $32, %rsp

    # Save arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A

    vmovsd %xmm0, 0(%rsp)    # alpha
    vmovsd %xmm1, 8(%rsp)    # beta

    # Load stack args: after 6 pushes + 32 bytes sub, they are at:
    # B: rsp+6*8+32+8 = rsp+88
    # C: rsp+96
    # D: rsp+104
    movq 88(%rsp), %rax      # B
    movq %rax, 16(%rsp)
    movq 96(%rsp), %rax      # C
    movq %rax, 24(%rsp)
    movq 104(%rsp), %rax     # D
    movq %rax, 16(%rsp)      # this is wrong, fix below

    # Actually fix: store D at 16(%rsp), B at 24(%rsp), C at 32(%rsp)
    movq 104(%rsp), %rax
    movq %rax, 16(%rsp)      # D
    movq 88(%rsp), %rax
    movq %rax, 24(%rsp)      # B
    movq 96(%rsp), %rax
    movq %rax, 32(%rsp)      # C

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    xorl %r8d, %r8d         # i = 0
.L1_outer_i:
    cmpq %r12, %r8
    jge .L1_done

    # A_row = A + i*nk*8
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %r9   # r9 = A + i*nk*8

    # tmp_row = tmp + i*nj*8
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r10  # r10 = tmp + i*nj*8

    # j = 0
    xorl %r11d, %r11d
.L1_inner_j:
    cmpq %r13, %r11
    jge .L1_next_i

    # scalar j: acc = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    movq 24(%rsp), %rdi          # B
    vmovsd 0(%rsp), %xmm5        # alpha
    xorl %ecx, %ecx
.L1_scalar_k:
    cmpq %r14, %rcx
    jge .L1_scalar_k_done

    vmovsd (%r9,%rcx,8), %xmm1
    vmulsd %xmm5, %xmm1, %xmm1
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    vmovsd (%rdi,%rax,8), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm0

    incq %rcx
    jmp .L1_scalar_k
.L1_scalar_k_done:

    vmovsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .L1_inner_j

.L1_next_i:
    incq %r8
    jmp .L1_outer_i
.L1_done:

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    movq 16(%rsp), %rdx   # D
    movq 32(%rsp), %rsi   # C
    vmovsd 8(%rsp), %xmm6 # beta

    xorl %r8d, %r8d      # i = 0
.L2_outer_i:
    cmpq %r12, %r8
    jge .L2_done

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r9   # tmp_row

    movq %r8, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %r10  # D_row

    xorl %r11d, %r11d
.L2_inner_j:
    cmpq %r15, %r11
    jge .L2_next_i

    vmovsd (%r10,%r11,8), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0

    xorl %ecx, %ecx
.L2_scalar_k:
    cmpq %r13, %rcx
    jge .L2_scalar_k_done

    vmovsd (%r9,%rcx,8), %xmm2
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r11, %rax
    vmovsd (%rsi,%rax,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0

    incq %rcx
    jmp .L2_scalar_k
.L2_scalar_k_done:

    vmovsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .L2_inner_j

.L2_next_i:
    incq %r8
    jmp .L2_outer_i
.L2_done:

    # Restore stack
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
