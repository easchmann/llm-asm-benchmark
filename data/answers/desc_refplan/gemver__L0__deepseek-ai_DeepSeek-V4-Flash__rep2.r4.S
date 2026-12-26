    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout after pushes:
    # 0(%rsp) = r15, 8 = r14, 16 = r13, 24 = r12, 32 = rbx, 40 = return addr
    # Original stack args: w at 48(%rsp), x at 56, y at 64, z at 72

    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %r12        # z

    # Preserve alpha, beta in xmm8, xmm9 (callee-saved for xmm)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Register usage:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # rbx = y
    # r12 = z
    # r13 = row pointer (A + i*n)
    # r14 = loop counter / temp
    # r15 = n

    movq %rdi, %r15            # n
    movq %rdi, %r14
    andq $-4, %r14             # r14 = n & ~3 (largest multiple of 4 ≤ n)

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl %edi, %edi            # i = 0
.L1_outer:
    cmpq %r15, %rdi
    jge .L1_done

    # Broadcast u1[i], u2[i]
    vmovsd (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm2
    vmovsd (%r8,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm3

    # Row pointer: A + i*n
    movq %rsi, %r13
    imulq %r15, %rdi
    leaq (%rsi,%rdi,8), %r13

    # j = 0
    xorl %eax, %eax
.L1_inner:
    cmpq %r14, %rax
    jge .L1_tail
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_inner

.L1_tail:
    cmpq %r15, %rax
    jge .L1_next
    vmovsd (%rcx,%rax,8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd (%r13,%rax,8), %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    jmp .L1_tail

.L1_next:
    incq %rdi                  # i++
    jmp .L1_outer
.L1_done:

    # Step 2: x[c] += beta * A^T y  (for each row r: x += beta * y[r] * A[r,:])
    xorl %edi, %edi            # r = 0
.L2_outer:
    cmpq %r15, %rdi
    jge .L2_done

    # Broadcast beta*y[r]
    vmovsd (%rbx,%rdi,8), %xmm0
    vmulpd %xmm9, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # Row pointer: A + r*n
    movq %rsi, %r13
    imulq %r15, %rdi
    leaq (%rsi,%rdi,8), %r13

    # column c = 0
    xorl %eax, %eax
.L2_inner:
    cmpq %r14, %rax
    jge .L2_tail
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq $4, %rax
    jmp .L2_inner

.L2_tail:
    cmpq %r15, %rax
    jge .L2_next
    vmovsd (%r13,%rax,8), %xmm3
    vmulpd %xmm2, %xmm3, %xmm3
    vmovsd (%r11,%rax,8), %xmm4
    vaddpd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L2_tail

.L2_next:
    incq %rdi                  # r++
    jmp .L2_outer
.L2_done:

    # Step 3: x[i] += z[i]
    xorl %eax, %eax
.L3_loop:
    cmpq %r15, %rax
    jge .L3_done
    # vector part
    cmpq %r14, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_loop
.L3_tail:
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .L3_loop
.L3_done:

    # Step 4: w[i] += alpha * (A[i,:] · x)
    xorl %edi, %edi            # i = 0
.L4_outer:
    cmpq %r15, %rdi
    jge .L4_done

    # Row pointer
    movq %rsi, %r13
    imulq %r15, %rdi
    leaq (%rsi,%rdi,8), %r13

    # Dot product accumulator (ymm7)
    vxorps %ymm7, %ymm7, %ymm7

    # j = 0
    xorl %eax, %eax
.L4_inner:
    cmpq %r14, %rax
    jge .L4_tail
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm7, %ymm7
    addq $4, %rax
    jmp .L4_inner

.L4_tail:
    cmpq %r15, %rax
    jge .L4_reduce
    vmovsd (%r13,%rax,8), %xmm0
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    incq %rax
    jmp .L4_tail

.L4_reduce:
    # Sum all lanes of ymm7 horizontally (use xmm7 lower part, add upper halves)
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vmovhlps %xmm7, %xmm7, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    # dot is now in xmm7[0]
    # w[i] += alpha * dot
    vmovsd (%r10,%rdi,8), %xmm1
    vfmadd231sd %xmm8, %xmm7, %xmm1   # xmm1 = xmm1 + alpha*xmm7
    vmovsd %xmm1, (%r10,%rdi,8)

    incq %rdi                  # i++
    jmp .L4_outer
.L4_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
