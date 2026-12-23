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
    subq $48, %rsp

    # Save all arguments to stack
    movq %rdi, 0(%rsp)       # ni
    movq %rsi, 8(%rsp)       # nj
    movq %rdx, 16(%rsp)      # nk
    movq %rcx, 24(%rsp)      # nl
    vmovsd %xmm0, 32(%rsp)   # alpha
    vmovsd %xmm1, 40(%rsp)   # beta
    
    # Stack args: after 6 pushes + 48 sub, offset = 48+48=96
    # B at rsp+96+8=104, C at rsp+96+16=112, D at rsp+96+24=120
    movq 104(%rsp), %rax
    movq %rax, %r12          # B
    movq 112(%rsp), %rax
    movq %rax, %r13          # C
    movq 120(%rsp), %rax
    movq %rax, %r14          # D

    # Copy pointers that are in registers
    movq %r8, %r15           # tmp
    movq %r9, %rbx           # A

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq 0(%rsp), %rbp       # ni
    movq 8(%rsp), %rax       # nj
    movq 16(%rsp), %rcx      # nk
    
    xorl %r8d, %r8d         # i = 0
.L1_outer_i:
    cmpq %rbp, %r8
    jge .L1_done

    # A_row = A + i*nk*8
    movq %r8, %r9
    imulq %rcx, %r9
    leaq (%rbx,%r9,8), %r10  # r10 = A + i*nk*8

    # tmp_row = tmp + i*nj*8
    movq %r8, %r9
    imulq %rax, %r9
    leaq (%r15,%r9,8), %r11  # r11 = tmp + i*nj*8

    # j = 0
    xorl %r9d, %r9d
.L1_inner_j:
    cmpq %rax, %r9
    jge .L1_next_i

    # scalar j: acc = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd 32(%rsp), %xmm5   # alpha
    xorl %edx, %edx           # k = 0
.L1_scalar_k:
    cmpq %rcx, %rdx
    jge .L1_scalar_k_done

    vmovsd (%r10,%rdx,8), %xmm1
    vmulsd %xmm5, %xmm1, %xmm1
    movq %rdx, %rsi
    imulq %rax, %rsi
    addq %r9, %rsi
    vmovsd (%r12,%rsi,8), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm0

    incq %rdx
    jmp .L1_scalar_k
.L1_scalar_k_done:

    vmovsd %xmm0, (%r11,%r9,8)
    incq %r9
    jmp .L1_inner_j

.L1_next_i:
    incq %r8
    jmp .L1_outer_i
.L1_done:

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    movq 0(%rsp), %rbp       # ni
    movq 8(%rsp), %rcx       # nj
    movq 24(%rsp), %rax      # nl
    vmovsd 40(%rsp), %xmm6   # beta

    xorl %r8d, %r8d         # i = 0
.L2_outer_i:
    cmpq %rbp, %r8
    jge .L2_done

    # tmp_row = tmp + i*nj*8
    movq %r8, %r9
    imulq %rcx, %r9
    leaq (%r15,%r9,8), %r10  # r10 = tmp_row

    # D_row = D + i*nl*8
    movq %r8, %r9
    imulq %rax, %r9
    leaq (%r14,%r9,8), %r11  # r11 = D_row

    # j = 0
    xorl %r9d, %r9d
.L2_inner_j:
    cmpq %rax, %r9
    jge .L2_next_i

    vmovsd (%r11,%r9,8), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0

    xorl %edx, %edx         # k = 0
.L2_scalar_k:
    cmpq %rcx, %rdx
    jge .L2_scalar_k_done

    vmovsd (%r10,%rdx,8), %xmm2
    movq %rdx, %rsi
    imulq %rax, %rsi
    addq %r9, %rsi
    vmovsd (%r13,%rsi,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0

    incq %rdx
    jmp .L2_scalar_k
.L2_scalar_k_done:

    vmovsd %xmm0, (%r11,%r9,8)
    incq %r9
    jmp .L2_inner_j

.L2_next_i:
    incq %r8
    jmp .L2_outer_i
.L2_done:

    # Restore stack
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
