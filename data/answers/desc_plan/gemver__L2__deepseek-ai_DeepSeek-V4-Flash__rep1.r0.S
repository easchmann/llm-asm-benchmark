.section .text
.globl gemver

gemver:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments into callee-saved/stable registers
    movq %rdi, %rbx              # n
    movq %rsi, %rbp              # A
    movq %rdx, %r12              # u1
    movq %rcx, %r13              # v1
    movq %r8, %r14               # u2
    movq %r9, %r15               # v2

    # Load stack arguments: w, x, y, z
    movq 8(%rsp), %rsi           # w
    movq 16(%rsp), %rdx          # x
    movq 24(%rsp), %rcx          # y
    movq 32(%rsp), %r8           # z

    # Preserve alpha, beta in xmm12, xmm13
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # Prepare vector iteration count: n_main = n & ~3
    movq %rbx, %r9
    andq $-4, %r9                # r9 = n_main
    movq %rbx, %r10
    andq $3, %r10                # r10 = n_rem

    # ------------- Step 1: A = A + u1*v1^T + u2*v2^T -------------
    xorq %rax, %rax              # i = 0
.L1_outer:
    cmpq %rbx, %rax
    jge .L1_done

    # Load u1[i], u2[i] and broadcast
    vmovsd (%r12,%rax,8), %xmm0  # u1[i]
    vmovsd (%r14,%rax,8), %xmm1  # u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Compute base offset for row i: i*n
    movq %rax, %rdx
    imulq %rbx, %rdx             # rdx = i*n

    xorq %rcx, %rcx              # j = 0
.L1_inner:
    cmpq %r9, %rcx                # j < n_main
    jge .L1_tail

    # A_offset = base + j
    leaq (%rdx,%rcx), %r11
    vmovupd (%r13,%rcx,8), %ymm2  # v1[j]
    vmovupd (%r15,%rcx,8), %ymm3  # v2[j]

    vmulpd %ymm0, %ymm2, %ymm4
    vmulpd %ymm1, %ymm3, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4    # u1[i]*v1[j] + u2[i]*v2[j]

    vmovupd (%rbp,%r11,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%r11,8)

    addq $4, %rcx
    jmp .L1_inner

.L1_tail:
    cmpq %rbx, %rcx
    jge .L1_next

    leaq (%rdx,%rcx), %r11
    vmovsd (%r13,%rcx,8), %xmm2   # v1[j]
    vmovsd (%r15,%rcx,8), %xmm3   # v2[j]

    vmulsd %xmm0, %xmm2, %xmm4
    vmulsd %xmm1, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4

    vmovsd (%rbp,%r11,8), %xmm6
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, (%rbp,%r11,8)

    incq %rcx
    jmp .L1_tail

.L1_next:
    incq %rax
    jmp .L1_outer
.L1_done:

    # ------------- Step 2: x = x + beta*A^T*y + z -------------
    # First add z to x
    xorq %rax, %rax
.L2_addz_loop:
    cmpq %r9, %rax
    jge .L2_addz_tail
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%r8,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq $4, %rax
    jmp .L2_addz_loop
.L2_addz_tail:
    cmpq %rbx, %rax
    jge .L2_addz_done
    vmovsd (%rdx,%rax,8), %xmm0
    vmovsd (%r8,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rax,8)
    incq %rax
    jmp .L2_addz_tail
.L2_addz_done:

    # Now accumulate beta*A^T*y into x
    xorq %rax, %rax              # i = 0
.L2_outer:
    cmpq %rbx, %rax
    jge .L2_done

    # scalar s = beta * y[i]
    vmovsd (%rcx,%rax,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm7    # broadcast s

    # base offset = i*n
    movq %rax, %rdx
    imulq %rbx, %rdx

    xorq %r11, %r11              # j = 0
.L2_inner:
    cmpq %r9, %r11
    jge .L2_tail

    leaq (%rdx,%r11), %rsi_temp <- This label is not valid; we need to use a different register
    # compute A_offset = rdx + r11
    movq %rdx, %rsi_temp
    addq %r11, %rsi_temp
    vmovupd (%rbp,%rsi_temp,8), %ymm8     # A[i][j]
    vmovupd (%rdx_x,%r11,8), %ymm9        # x[j]

    vmulpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm10, %ymm9, %ymm9
    vmovupd %ymm9, (%rdx_x,%r11,8)

    addq $4, %r11
    jmp .L2_inner

.L2_tail:
    cmpq %rbx, %r11
    jge .L2_next
    leaq (%rdx,%r11), %rsi_temp
    vmovsd (%rbp,%rsi_temp,8), %xmm8
    vmovsd (%rdx_x,%r11,8), %xmm9
    vmulsd %xmm0, %xmm8, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmovsd %xmm9, (%rdx_x,%r11,8)
    incq %r11
    jmp .L2_tail

.L2_next:
    incq %rax
    jmp .L2_outer
.L2_done:

    # ------------- Step 3: w = w + alpha*A*x -------------
    xorq %rax, %rax              # i = 0
.L3_outer:
    cmpq %rbx, %rax
    jge .L3_done

    # base offset = i*n
    movq %rax, %rdx
    imulq %rbx, %rdx

    vxorpd %ymm13_acc, %ymm13_acc, %ymm13_acc   # accumulator = 0

    xorq %r11, %r11              # j = 0
.L3_inner:
    cmpq %r9, %r11
    jge .L3_tail

    leaq (%rdx,%r11), %rsi_temp
    vmovupd (%rbp,%rsi_temp,8), %ymm14
    vmovupd (%rdx_x,%r11,8), %ymm15
    vmulpd %ymm14, %ymm15, %ymm14
    vaddpd %ymm14, %ymm13_acc, %ymm13_acc

    addq $4, %r11
    jmp .L3_inner

.L3_tail:
    cmpq %rbx, %r11
    jge .L3_reduce

    leaq (%rdx,%r11), %rsi_temp
    vmovsd (%rbp,%rsi_temp,8), %xmm14
    vmovsd (%rdx_x,%r11,8), %xmm15
    vmulsd %xmm14, %xmm15, %xmm14
    vaddsd %xmm14, %xmm13_acc, %xmm13_acc

    incq %r11
    jmp .L3_tail

.L3_reduce:
    # Horizontal sum of ymm13_acc -> scalar xmm0
    vextractf128 $1, %ymm13_acc, %xmm1
    vaddpd %xmm1, %xmm13_acc, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # multiply by alpha
    vmulsd %xmm12, %xmm0, %xmm0

    # w[i] += result
    vmovsd (%rsi,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rax,8)

    incq %rax
    jmp .L3_outer
.L3_done:

    vzeroupper

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
