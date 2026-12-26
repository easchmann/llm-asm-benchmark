    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # args: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=u1, r9=v1,
    #       stack: 16(%rbp)=u2, 24(%rbp)=v2, 32(%rbp)=w, 40(%rbp)=x, 48(%rbp)=y, 56(%rbp)=z
    movq  %rdi, %r10           # n
    movsd %xmm0, %xmm14        # alpha (already in xmm0)
    movsd %xmm1, %xmm15        # beta

    movq  16(%rbp), %r11       # u2
    movq  24(%rbp), %r12       # v2
    movq  32(%rbp), %r13       # w
    movq  40(%rbp), %r14       # x
    movq  48(%rbp), %r15       # y
    movq  56(%rbp), %rbx       # z

    # ---------- Step1: A = A + u1*v1^T + u2*v2^T ----------
    xorl %eax, %eax
.L1_i:
    cmpq %rax, %r10
    jle .L1_end_i              # exit when i >= n
    movq  %rax, %rcx
    imulq %r10, %rcx           # i*n
    movsd (%r8,%rax,8), %xmm0  # u1[i]
    movsd (%r11,%rax,8), %xmm1 # u2[i]
    xorl %edx, %edx
.L1_j:
    cmpq %rdx, %r10
    jle .L1_end_j              # exit when j >= n
    # offset = i*n + j
    movq  %rcx, %rsi
    addq  %rdx, %rsi
    # compute A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd (%r9,%rdx,8), %xmm2   # v1[j]
    movsd (%r12,%rdx,8), %xmm3  # v2[j]
    mulsd %xmm0, %xmm2          # u1[i]*v1[j]
    mulsd %xmm1, %xmm3          # u2[i]*v2[j]
    addsd %xmm3, %xmm2
    addsd (%rcx,%rdx,8), %xmm2  # + old A[i,j]
    movsd %xmm2, (%rcx,%rdx,8)
    incq %rdx
    jmp .L1_j
.L1_end_j:
    incq %rax
    jmp .L1_i
.L1_end_i:

    # ---------- Step2: x = x + beta * A^T * y + z ----------
    xorl %eax, %eax
.L2_i:
    cmpq %rax, %r10
    jle .L2_end_i              # exit when i >= n
    vxorpd %xmm2, %xmm2, %xmm2   # sum = 0
    xorl %edx, %edx
.L2_j:
    cmpq %rdx, %r10
    jle .L2_end_j              # exit when j >= n
    # offset = j*n + i  (for transpose)
    movq  %rdx, %rsi
    imulq %r10, %rsi
    addq  %rax, %rsi
    movsd (%rcx,%rsi,8), %xmm3   # A[j,i]
    movsd (%r15,%rdx,8), %xmm4   # y[j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    incq  %rdx
    jmp .L2_j
.L2_end_j:
    # x[i] += beta * sum + z[i]
    mulsd %xmm15, %xmm2
    addsd (%rbx,%rax,8), %xmm2
    addsd (%r14,%rax,8), %xmm2
    movsd %xmm2, (%r14,%rax,8)
    incq %rax
    jmp .L2_i
.L2_end_i:

    # ---------- Step3: w = w + alpha * A * x ----------
    xorl %eax, %eax
.L3_i:
    cmpq %rax, %r10
    jle .L3_end_i              # exit when i >= n
    vxorpd %xmm2, %xmm2, %xmm2  # sum = 0
    xorl %edx, %edx
.L3_j:
    cmpq %rdx, %r10
    jle .L3_end_j              # exit when j >= n
    movq  %rax, %rsi
    imulq %r10, %rsi
    addq  %rdx, %rsi
    movsd (%rcx,%rsi,8), %xmm3   # A[i,j]
    movsd (%r14,%rdx,8), %xmm4   # x[j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    incq %rdx
    jmp .L3_j
.L3_end_j:
    mulsd %xmm14, %xmm2        # alpha * sum
    addsd (%r13,%rax,8), %xmm2 # + w[i]
    movsd %xmm2, (%r13,%rax,8) # store w[i]
    incq %rax
    jmp .L3_i
.L3_end_i:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gemver, .-gemver
