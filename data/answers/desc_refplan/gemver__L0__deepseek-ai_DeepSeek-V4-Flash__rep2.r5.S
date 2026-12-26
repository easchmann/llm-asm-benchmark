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

    # Stack layout:
    # Original stack args: w at 48(%rsp), x at 56, y at 64, z at 72
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %r12        # z

    # Preserve alpha, beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Register usage:
    # rdi = n (preserved)
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # rbx = y
    # r12 = z
    # r13 = row pointer
    # r14 = vector loop limit (n & ~3)
    # r15 = outer loop counter / temp

    movq %rdi, %r14
    andq $-4, %r14             # r14 = n & ~3
    
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl %r15d, %r15d          # i = 0
.L1_outer:
    cmpq %rdi, %r15
    jge .L1_done

    # Broadcast u1[i], u2[i]
    vmovsd (%rdx,%r15,8), %xmm0
    vbroadcastsd %xmm0, %ymm2
    vmovsd (%r8,%r15,8), %xmm0
    vbroadcastsd %xmm0, %ymm3
    
    # Row pointer: A + i*n
    movq %r15, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13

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
    cmpq %rdi, %rax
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
    incq %r15
    jmp .L1_outer
.L1_done:

    # Step 2: x[c] += beta * A^T y
    xorl %r15d, %r15d          # r = 0
.L2_outer:
    cmpq %rdi, %r15
    jge .L2_done

    # Broadcast beta*y[r]
    vmovsd (%rbx,%r15,8), %xmm0
    vmulpd %xmm9, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # Row pointer: A + r*n
    movq %r15, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13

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
    cmpq %rdi, %rax
    jge .L2_next
    vmovsd (%r13,%rax,8), %xmm3
    vmulpd %xmm2, %xmm3, %xmm3
    vmovsd (%r11,%rax,8), %xmm4
    vaddpd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L2_tail

.L2_next:
    incq %r15
    jmp .L2_outer
.L2_done:

    # Step 3: x[i] += z[i]
    xorl %eax, %eax
.L3_loop:
    cmpq %rdi, %rax
    jge .L3_done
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
    xorl %r15d, %r15d          # i = 0
.L4_outer:
    cmpq %rdi, %r15
    jge .L4_done

    # Row pointer
    movq %r15, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13

    # Dot product accumulator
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
    cmpq %rdi, %rax
    jge .L4_reduce
    vmovsd (%r13,%rax,8), %xmm0
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    incq %rax
    jmp .L4_tail

.L4_reduce:
    # Horizontal sum of ymm7
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vmovhlps %xmm7, %xmm7, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    # dot in xmm7[0]

    # w[i] += alpha * dot
    vmovsd (%r10,%r15,8), %xmm1
    vfmadd231sd %xmm8, %xmm7, %xmm1
    vmovsd %xmm1, (%r10,%r15,8)

    incq %r15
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
