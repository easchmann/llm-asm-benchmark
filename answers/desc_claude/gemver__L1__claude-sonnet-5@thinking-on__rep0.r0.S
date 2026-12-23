    .text
    .globl gemver
    .type gemver,@function

gemver:
    # incoming:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # stack: w, x, y, z (at entry: 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp))

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # after 6 pushes (48 bytes), stack args are at:
    # w: 56(%rsp)  x: 64(%rsp)  y: 72(%rsp)  z: 80(%rsp)
    mov 56(%rsp), %r10     # w
    mov 64(%rsp), %r11     # x
    mov 72(%rsp), %rax     # y
    mov 80(%rsp), %rbx     # z

    # broadcast alpha/beta before xmm0/xmm1 get reused
    vbroadcastsd %xmm0, %ymm13    # ymm13 / xmm13 = alpha (replicated)
    vbroadcastsd %xmm1, %ymm12    # ymm12 / xmm12 = beta  (replicated)

    # n8 = n*8 (row stride in bytes); n4 = n rounded down to multiple of 4
    mov %rdi, %r14
    shl $3, %r14
    mov %rdi, %r15
    and $-4, %r15

    # ---------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    mov %rsi, %r12        # r12 = rowptr = A
    xor %rbp, %rbp        # i = 0
s1_outer:
    cmp %rdi, %rbp
    jge s1_done

    vbroadcastsd (%rdx,%rbp,8), %ymm0   # u1[i]
    vbroadcastsd (%r8,%rbp,8), %ymm1    # u2[i]

    xor %r13, %r13        # j = 0
s1_vec:
    cmp %r15, %r13
    jge s1_rem
    vmovupd (%r12,%r13,8), %ymm2
    vmovupd (%rcx,%r13,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%r9,%r13,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r12,%r13,8)
    add $4, %r13
    jmp s1_vec
s1_rem:
    cmp %rdi, %r13
    jge s1_inner_done
    vmovsd (%r12,%r13,8), %xmm2
    vmovsd (%rcx,%r13,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%r9,%r13,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%r12,%r13,8)
    inc %r13
    jmp s1_rem
s1_inner_done:
    add %r14, %r12
    inc %rbp
    jmp s1_outer
s1_done:

    # ---------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ---------------------------------------------------------
    xor %rbp, %rbp        # i = 0
s2_outer:
    cmp %rdi, %rbp
    jge s2_done

    lea (%rsi,%rbp,8), %r12     # colptr = A + i*8
    vxorpd %xmm2, %xmm2, %xmm2  # sum = 0
    xor %r13, %r13              # j = 0
s2_inner:
    cmp %rdi, %r13
    jge s2_inner_done
    vmovsd (%r12), %xmm3            # A[j][i]
    vmovsd (%rax,%r13,8), %xmm4     # y[j]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add %r14, %r12
    inc %r13
    jmp s2_inner
s2_inner_done:
    vmulsd %xmm12, %xmm2, %xmm2     # sum *= beta
    vmovsd (%r11,%rbp,8), %xmm3     # x[i]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rbp,8)
    inc %rbp
    jmp s2_outer
s2_done:

    # ---------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ---------------------------------------------------------
    xor %r13, %r13
s3_vec:
    cmp %r15, %r13
    jge s3_rem
    vmovupd (%r11,%r13,8), %ymm0
    vmovupd (%rbx,%r13,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    add $4, %r13
    jmp s3_vec
s3_rem:
    cmp %rdi, %r13
    jge s3_done
    vmovsd (%r11,%r13,8), %xmm0
    vmovsd (%rbx,%r13,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r13,8)
    inc %r13
    jmp s3_rem
s3_done:

    # ---------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------
    mov %rsi, %r12        # rowptr = A
    xor %rbp, %rbp        # i = 0
s4_outer:
    cmp %rdi, %rbp
    jge s4_done

    vxorpd %ymm2, %ymm2, %ymm2   # vector accumulator = 0
    xor %r13, %r13                # j = 0
s4_vec:
    cmp %r15, %r13
    jge s4_reduce
    vmovupd (%r12,%r13,8), %ymm3
    vmovupd (%r11,%r13,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add $4, %r13
    jmp s4_vec
s4_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2[0] = full sum so far
s4_rem:
    cmp %rdi, %r13
    jge s4_apply
    vmovsd (%r12,%r13,8), %xmm3
    vmovsd (%r11,%r13,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc %r13
    jmp s4_rem
s4_apply:
    vmulsd %xmm13, %xmm2, %xmm2     # *= alpha
    vmovsd (%r10,%rbp,8), %xmm3     # w[i]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r10,%rbp,8)
    add %r14, %r12
    inc %rbp
    jmp s4_outer
s4_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemver, .-gemver
