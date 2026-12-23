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
    subq $8, %rsp           # align stack to 16 after 6 pushes (48) + 8 = 56

    # Load B, C, D from stack
    movq 64(%rsp), %r10      # B
    movq 72(%rsp), %r11      # C
    movq 80(%rsp), %r12      # D

    # Save loop bounds
    movq %rdi, %r13          # save ni
    movq %rsi, %r14          # save nj
    movq %rdx, %r15          # save nk
    movq %rcx, %rbx          # save nl

    # Phase 1: tmp = alpha * A * B
    xorl %ebp, %ebp          # i = 0
.L1_outer:
    cmpq %r13, %rbp
    jge .L1_done

    # r13 was used for ni, now reuse as row pointer
    # tmp row: r8 + i * 8*nj
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%r8,%rax,8), %r13  # tmp row i

    # A row: r9 + i * 8*nk
    movq %rbp, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %r14  # A row i

    # Zero tmp row
    xorl %eax, %eax
    movq %r14, %rcx         # temp for nj
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L1_zero_tail
    vxorpd %ymm4, %ymm4, %ymm4
.L1_zero_vec:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .L1_zero_vec
.L1_zero_tail:
    movq %r14, %rcx
    andq $3, %rcx
    jz .L1_zero_done
.L1_zero_scalar:
    movq $0, (%r13,%rax,8)
    incq %rax
    decq %rcx
    jnz .L1_zero_scalar
.L1_zero_done:

    # k loop
    xorl %ebp, %ebp          # k = 0
.L1_k_loop:
    cmpq %r15, %rbp         # compare k with nk
    jge .L1_k_done

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2

    # B row: r10 + k * 8*nj
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %r15

    # j loop vector part
    movq %r14, %r9          # nj
    andq $-4, %r9           # nj & -4
    xorl %eax, %eax
.L1_j_vec:
    cmpq %r9, %rax
    jge .L1_j_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec

.L1_j_tail:
.L1_j_scalar:
    cmpq %r14, %rax
    jge .L1_j_done
    movsd (%r15,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r13,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop
.L1_k_done:

    incq %rbp          # was i, now increment i
    jmp .L1_outer
.L1_done:

    # Phase 2: D = beta * D + tmp * C
    xorl %ebp, %ebp          # i = 0
.L2_outer:
    cmpq %r13, %rbp         # compare with ni (was saved in r13)
    jge .L2_done

    # tmp row: r8 + i * 8*nj
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%r8,%rax,8), %r13

    # D row: r12 + i * 8*nl
    movq %rbp, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r14

    # Scale D row by beta
    vbroadcastsd %xmm1, %ymm3   # beta broadcast
    xorl %eax, %eax
    movq %rbx, %rdx             # nl
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .L2_scale_tail
.L2_scale_vec:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    decq %rdx
    jnz .L2_scale_vec
.L2_scale_tail:
    movq %rbx, %rdx
    andq $3, %rdx
    jz .L2_scale_done
.L2_scale_scalar:
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    decq %rdx
    jnz .L2_scale_scalar
.L2_scale_done:

    # j loop
    xorl %ebp, %ebp          # j = 0
.L2_j_loop:
    cmpq %r14, %rbp         # compare with nj
    jge .L2_j_done

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row: r11 + j * 8*nl
    movq %rbp, %rax
    imulq %rbx, %rax
    leaq (%r11,%rax,8), %r15

    # l loop vector part
    movq %rbx, %r9          # nl
    andq $-4, %r9
    xorl %eax, %eax
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_tail:
.L2_l_scalar:
    cmpq %rbx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r14,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop
.L2_j_done:

    incq %rbp          # was i, now increment i
    jmp .L2_outer
.L2_done:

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
