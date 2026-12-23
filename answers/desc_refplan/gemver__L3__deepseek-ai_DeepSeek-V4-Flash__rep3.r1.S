    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original A pointer in r13 (callee-saved)
    movq %rsi, %r13

    # Load stack args
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # Keep n and alpha/beta in registers
    movq %rdi, %r14        # n (will use r14 for n later, but save original alpha/beta)
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # n & -4 -> r15 for vector count
    movq %rdi, %r15
    andq $-4, %r15

    # Step 1: A += outer(u1,v1) + outer(u2,v2)
    xorl %r14d, %r14d      # i = 0
.Lloop1_row:
    cmpq %r14, %rdi
    jle .Lloop1_done

    # broadcast u1[i], u2[i]
    movsd (%rdx,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm6
    movsd (%r8,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm7

    # row pointer = r13 + i*n
    movq %r13, %rsi
    imulq %r14, %rsi
    addq %r13, %rsi

    xorl %eax, %eax        # j = 0
.Lloop1_col_vec:
    cmpq %r15, %rax
    jge .Lloop1_col_scalar
    vmovupd (%rcx,%rax,8), %ymm2
    vmovupd (%r9,%rax,8), %ymm3
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rax,8)
    addq $4, %rax
    jmp .Lloop1_col_vec

.Lloop1_col_scalar:
    cmpq %rdi, %rax
    jge .Lloop1_next_row
    movsd (%rcx,%rax,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    incq %rax
    jmp .Lloop1_col_scalar

.Lloop1_next_row:
    incq %r14
    jmp .Lloop1_row
.Lloop1_done:

    # Step 2: x += beta * A^T y
    xorl %r14d, %r14d      # r = 0
.Lloop2_row:
    cmpq %r14, %rdi
    jle .Lloop2_done

    # t = beta * y[r]
    movsd (%rbx,%r14,8), %xmm0
    mulsd %xmm9, %xmm0
    vbroadcastsd %xmm0, %ymm5

    # row pointer
    movq %r13, %rsi
    imulq %r14, %rsi
    addq %r13, %rsi

    xorl %eax, %eax        # c = 0
.Lloop2_col_vec:
    cmpq %r15, %rax
    jge .Lloop2_col_scalar
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lloop2_col_vec

.Lloop2_col_scalar:
    cmpq %rdi, %rax
    jge .Lloop2_next_row
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .Lloop2_col_scalar

.Lloop2_next_row:
    incq %r14
    jmp .Lloop2_row
.Lloop2_done:

    # Step 3: x += z
    xorl %eax, %eax
.Lloop3_vec:
    cmpq %r15, %rax
    jge .Lloop3_scalar
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lloop3_vec
.Lloop3_scalar:
    cmpq %rdi, %rax
    jge .Lloop3_done
    movsd (%r12,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .Lloop3_scalar
.Lloop3_done:

    # Step 4: w += alpha * A * x
    xorl %r14d, %r14d      # i = 0
.Lloop4_row:
    cmpq %r14, %rdi
    jle .Lloop4_done

    # row pointer
    movq %r13, %rsi
    imulq %r14, %rsi
    addq %r13, %rsi

    # dot product: ymm2 = 0
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %eax, %eax
.Lloop4_col_vec:
    cmpq %r15, %rax
    jge .Lloop4_col_scalar
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rax
    jmp .Lloop4_col_vec
.Lloop4_col_scalar:
    cmpq %rdi, %rax
    jge .Lloop4_reduce
    movsd (%rsi,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2   # add to low lane
    incq %rax
    jmp .Lloop4_col_scalar
.Lloop4_reduce:
    # horizontal sum of ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vunpckhpd %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    # ymm2[0] now dot product
    # Extract low lane properly: use vmovsd with two xmm registers
    vmovsd %xmm2, %xmm0, %xmm0  # This copies xmm2 to xmm0 (low 64 bits)
    mulsd %xmm8, %xmm0      # alpha * dot
    movsd (%r10,%r14,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%r14,8)

    incq %r14
    jmp .Lloop4_row
.Lloop4_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
