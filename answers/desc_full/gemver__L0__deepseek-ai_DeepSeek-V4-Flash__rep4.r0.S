    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # n
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta
    movq    %rdx, %rbx          # A
    movq    %rcx, %r15          # u1
    movq    %r8, %r12           # v1
    movq    %r9, %r13           # u2
    movq    8(%rbp), %r9        # v2  (at offset +8 from saved rbp since we pushed 5 regs + rbp? Actually offsets: we pushed rbp, then r15-r13-r12-r11-rbx? no, I'll use standard offsets)
    # Let's compute: after push rbp (8 bytes), push r15, r14, r13, r12, rbx => 6 pushes = 48 bytes added to stack pointer from original rsp.
    # Original args after return address: rbp+8 = first arg (n), rbp+16 = alpha, etc.
    # After pushes, the offsets still relative to rbp are unchanged because rbp is saved at bottom.
    movq    16(%rbp), %r10      # w  (offset 16)
    movq    24(%rbp), %r11      # x
    movq    32(%rbp), %r8       # y (store in r8)
    movq    40(%rbp), %rcx      # z

    # ===== Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rsi, %rsi          # i = 0
.L1_i:
    cmpq    %r14, %rsi
    jge     .L1_done
    imulq   %r14, %rsi, %rdx    # rdx = i*n
    movsd   (%r15,%rsi,8), %xmm10   # u1[i]
    movsd   (%r13,%rsi,8), %xmm11   # u2[i]
    xorq    %rdi, %rdi          # j = 0
.L1_j:
    cmpq    %r14, %rdi
    jge     .L1_j_done
    # A element address: (i*n+j)*8 + A
    movq    %rdx, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %rax
    # load v1[j], v2[j]
    movsd   (%r12,%rdi,8), %xmm12
    movsd   (%r9,%rdi,8), %xmm13
    # compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm12, %xmm10     # u1[i]*v1[j]
    mulsd   %xmm13, %xmm11     # u2[i]*v2[j]
    addsd   %xmm11, %xmm10     # sum
    addsd   (%rax), %xmm10     # add old A[i,j]
    movsd   %xmm10, (%rax)     # store back
    incq    %rdi
    jmp     .L1_j
.L1_j_done:
    incq    %rsi
    jmp     .L1_i
.L1_done:

    # ===== Loop 2: x[i] += beta * sum_j A[j][i] * y[j]
    xorq    %rsi, %rsi          # i = 0
.L2_i:
    cmpq    %r14, %rsi
    jge     .L2_done
    movsd   (%r11,%rsi,8), %xmm4     # x[i]
    movsd   %xmm9, %xmm5             # beta
    mulsd   %xmm4, %xmm5             # beta*x[i] (will accumulate)
    movsd   %xmm5, %xmm4             # tmp
    xorq    %rdi, %rdi              # j = 0
.L2_j:
    cmpq    %r14, %rdi
    jge     .L2_j_done
    # A[j][i] = A[j*n + i]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    movsd   (%rbx,%rax,8), %xmm6    # A[j][i]
    movsd   (%r8,%rdi,8), %xmm7     # y[j]
    mulsd   %xmm7, %xmm6            # A[j][i]*y[j]
    addsd   %xmm6, %xmm4            # tmp += ...
    incq    %rdi
    jmp     .L2_j
.L2_j_done:
    movsd   %xmm4, (%r11,%rsi,8)    # update x[i]
    incq    %rsi
    jmp     .L2_i
.L2_done:

    # ===== Loop 3: x[i] += z[i]
    xorq    %rsi, %rsi
.L3_i:
    cmpq    %r14, %rsi
    jge     .L3_done
    movsd   (%r11,%rsi,8), %xmm0
    addsd   (%rcx,%rsi,8), %xmm0
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L3_i
.L3_done:

    # ===== Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    xorq    %rsi, %rsi
.L4_i:
    cmpq    %r14, %rsi
    jge     .L4_done
    imulq   %r14, %rsi, %rdx        # i*n
    movsd   (%r10,%rsi,8), %xmm0    # w[i]
    xorq    %rdi, %rdi              # j
.L4_j:
    cmpq    %r14, %rdi
    jge     .L4_j_done
    # A[i][j]
    movq    %rdx, %rax
    addq    %rdi, %rax
    movsd   (%rbx,%rax,8), %xmm1
    movsd   (%r11,%rdi,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1            # A[i][j]*x[j]
    mulsd   %xmm8, %xmm1            # * alpha
    addsd   %xmm1, %xmm0            # w[i] += ...
    incq    %rdi
    jmp     .L4_j
.L4_j_done:
    movsd   %xmm0, (%r10,%rsi,8)    # store w[i]
    incq    %rsi
    jmp     .L4_i
.L4_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
