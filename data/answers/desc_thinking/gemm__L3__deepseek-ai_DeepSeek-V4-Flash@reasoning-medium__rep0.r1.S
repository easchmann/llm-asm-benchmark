    .text
    .globl gemm
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to saved registers
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    # rcx = C, r8 = A, r9 = B remain

    # Compute strides:
    # C/B stride = nj * 8
    movq %r13, %rbx
    shlq $3, %rbx        # rbx = nj*8
    # A stride = nk * 8
    movq %r14, %rbp
    shlq $3, %rbp        # rbp = nk*8

    # Scale C by beta
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta (replicated 4 times)
    xorl %r15d, %r15d     # i = 0
.Lscale_i:
    cmpq %r12, %r15
    jge .Lscale_done
    # compute C row pointer: rax = C + i*rbx
    movq %r15, %rax
    imulq %rbx, %rax
    addq %rcx, %rax
    # j = 0
    xorl %r11d, %r11d
.Lscale_j:
    cmpq %r13, %r11
    jge .Lscale_next_i
    # check if j+4 <= nj
    movq %r13, %rdi
    subq %r11, %rdi
    cmpq $4, %rdi
    jl .Lscale_scalar
    # vector of 4
    vmovupd (%rax,%r11,8), %ymm2   # load C
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r11,8)
    addq $4, %r11
    jmp .Lscale_j
.Lscale_scalar:
    vmovsd (%rax,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%r11,8)
    incq %r11
    jmp .Lscale_j
.Lscale_next_i:
    incq %r15
    jmp .Lscale_i
.Lscale_done:

    # Now multiplication: C = alpha*A*B + C (C already beta*C)
    xorl %r15d, %r15d     # i = 0
.L_outer_i:
    cmpq %r12, %r15
    jge .L_done
    # C_row pointer in r10
    movq %r15, %rax
    imulq %rbx, %rax
    addq %rcx, %rax
    movq %rax, %r10        # r10 = C_row
    # A_row pointer in r11
    movq %r15, %rax
    imulq %rbp, %rax
    addq %r8, %rax
    movq %rax, %r11        # r11 = A_row

    xorl %edx, %edx        # k = 0
.L_inner_k:
    cmpq %r14, %rdx
    jge .L_next_i
    # a_ik = alpha * A[i][k]
    movsd (%r11,%rdx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = a_ik repeated

    # B_row pointer in rax
    movq %rdx, %rax
    imulq %rbx, %rax
    addq %r9, %rax        # rax = B_row

    # j loop
    xorl %esi, %esi        # j = 0
.L_j_loop:
    cmpq %r13, %rsi
    jge .L_next_k
    # check vector
    movq %r13, %rdi
    subq %rsi, %rdi
    cmpq $4, %rdi
    jl .L_j_scalar
    vmovupd (%rax,%rsi,8), %ymm4   # B
    vmovupd (%r10,%rsi,8), %ymm5   # C
    vmulpd %ymm3, %ymm4, %ymm6     # product
    vaddpd %ymm5, %ymm6, %ymm5
    vmovupd %ymm5, (%r10,%rsi,8)
    addq $4, %rsi
    jmp .L_j_loop
.L_j_scalar:
    vmovsd (%rax,%rsi,8), %xmm4
    vmovsd (%r10,%rsi,8), %xmm5
    vmulsd %xmm3, %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r10,%rsi,8)
    incq %rsi
    jmp .L_j_loop
.L_next_k:
    incq %rdx
    jmp .L_inner_k
.L_next_i:
    incq %r15
    jmp .L_outer_i
.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
