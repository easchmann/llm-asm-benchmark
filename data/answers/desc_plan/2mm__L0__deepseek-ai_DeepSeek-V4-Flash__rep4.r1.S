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

    # Save arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A

    # Save alpha and beta on stack
    subq $16, %rsp
    vmovsd %xmm0, 0(%rsp)    # alpha
    vmovsd %xmm1, 8(%rsp)    # beta

    # Load stack args (after 6 pushes + 16 bytes sub, B is at rsp+48+16=64, C at rsp+72, D at rsp+80)
    movq 64(%rsp), %rdi      # B
    movq 72(%rsp), %rsi      # C
    movq 80(%rsp), %rdx      # D

    # Save B, C, D in local stack area (overwrite alpha/beta storage or use new slots)
    # We'll push them after alpha/beta for simplicity
    pushq %rdi               # B
    pushq %rsi               # C
    pushq %rdx               # D

    # Now stack layout (from top of rsp):
    # [D], [C], [B], [alpha], [beta], then saved regs...

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    xorl %r8d, %r8d         # i = 0
.L1_outer_i:
    cmpq %r12, %r8
    jge .L1_done

    # Compute A_row = A + i*nk*8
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

    # scalar j
    vxorpd %xmm0, %xmm0, %xmm0
    movq 16(%rsp), %rdi          # B (since stack: D=0, C=8, B=16 relative to new rsp)
    vmovsd 24(%rsp), %xmm5       # alpha (at offset 24 after 3 pushes)
    xorl %ecx, %ecx
.L1_scalar_k:
    cmpq %r14, %rcx
    jge .L1_scalar_k_done

    vmovsd (%r9,%rcx,8), %xmm1
    vmulsd %xmm5, %xmm1, %xmm1
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rdi,%rax,8), %rax
    vmovsd (%rax), %xmm3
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
    movq 0(%rsp), %rdx   # D
    movq 8(%rsp), %rsi   # C
    vmovsd 32(%rsp), %xmm6  # beta (at offset 32: 3 pushes + 16 sub = 24, plus 8 for beta)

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
    leaq (%rsi,%rax,8), %rax
    vmovsd (%rax), %xmm3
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
    addq $24, %rsp   # remove pushed B,C,D
    addq $16, %rsp   # remove alpha/beta storage

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
