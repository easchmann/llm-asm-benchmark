.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save arguments
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rdx = A, rcx = u1, r8 = v1, r9 = u2
    # Stack: v2, w, x, y, z at 16(%rbp), 24(%rbp), 32(%rbp), 40(%rbp), 48(%rbp)

    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -16(%rbp)     # alpha
    movsd   %xmm1, -24(%rbp)     # beta
    movq    %rdx, -32(%rbp)      # A
    movq    %rcx, -40(%rbp)      # u1
    movq    %r8, -48(%rbp)       # v1
    movq    %r9, -56(%rbp)       # u2
    movq    16(%rbp), -64(%rbp)  # v2
    movq    24(%rbp), -72(%rbp)  # w
    movq    32(%rbp), -80(%rbp)  # x
    movq    40(%rbp), -88(%rbp)  # y
    movq    48(%rbp), -96(%rbp)  # z

    # Load n into r12 for comparison
    movq    -8(%rbp), %r12

    # If n == 0, just return
    testq   %r12, %r12
    je      .L_end

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1
    #   for j in 0..n-1
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    # Register assignments:
    # rbx = A, r13 = u1, r14 = v1, r11 = u2, r15 = v2
    # rax = i, rcx = j

    movq    -32(%rbp), %rbx     # A
    movq    -40(%rbp), %r13     # u1
    movq    -48(%rbp), %r14     # v1
    movq    -56(%rbp), %r11     # u2
    movq    -64(%rbp), %r15     # v2

    xorl    %eax, %eax          # i = 0
.L_p1_i:
    cmpq    %r12, %rax
    jge     .L_p1_done

    # Load u1[i] and u2[i]
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1

    # Calculate row pointer: A + i*n*8
    movq    %rax, %rcx
    mulq    %r12
    salq    $3, %rcx              # *8
    leaq    (%rbx,%rcx), %r11     # row pointer (overwriting r11, but we already loaded u2[i])

    xorl    %ecx, %ecx            # j = 0
.L_p1_j:
    cmpq    %r12, %rcx
    jge     .L_p1_i_done

    # Load v1[j] and v2[j]
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2          # u1[i]*v1[j]
    movsd   (%r15,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3          # u2[i]*v2[j]
    addsd   %xmm3, %xmm2          # sum

    # Add to A[i*n+j]
    movsd   (%r11,%rcx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L_p1_j
.L_p1_i_done:
    incq    %rax
    jmp     .L_p1_i
.L_p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # for i in 0..n-1
    #   sum = 0
    #   for j in 0..n-1
    #     sum += A[j*n+i] * y[j]
    #   x[i] += beta * sum

    movq    -32(%rbp), %r13     # A
    movq    -88(%rbp), %r14     # y
    movq    -80(%rbp), %r15     # x
    movsd   -24(%rbp), %xmm0    # beta

    xorl    %eax, %eax          # i = 0
.L_p2_i:
    cmpq    %r12, %rax
    jge     .L_p2_done

    # Compute sum for column i
    xorpd   %xmm1, %xmm1        # sum = 0 (scalar)
    xorl    %ecx, %ecx          # j = 0
.L_p2_j:
    cmpq    %r12, %rcx
    jge     .L_p2_add

    # A[j*n + i]
    movq    %rcx, %r11
    mulq    %r12
    salq    $3, %r11
    leaq    (%r13,%r11), %r11   # base for row j
    # A[j*n+i] is at r11 + i*8
    movsd   (%r11,%rax,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rcx
    jmp     .L_p2_j
.L_p2_add:
    # x[i] += beta * sum
    mulsd   %xmm0, %xmm1
    movsd   (%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15,%rax,8)

    incq    %rax
    jmp     .L_p2_i
.L_p2_done:

    # Phase 3: x[i] += z[i]
    movq    -96(%rbp), %rbx     # z
    movq    -80(%rbp), %r13     # x
    xorl    %eax, %eax          # i = 0
.L_p3:
    cmpq    %r12, %rax
    jge     .L_p3_done
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_p3
.L_p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # for i in 0..n-1
    #   sum = 0
    #   for j in 0..n-1
    #     sum += A[i*n+j] * x[j]
    #   w[i] += alpha * sum

    movq    -32(%rbp), %r13     # A
    movq    -80(%rbp), %r14     # x
    movq    -72(%rbp), %r15     # w
    movsd   -16(%rbp), %xmm0    # alpha

    xorl    %eax, %eax          # i = 0
.L_p4_i:
    cmpq    %r12, %rax
    jge     .L_end

    # Compute sum for row i
    xorpd   %xmm1, %xmm1        # sum = 0
    # Row pointer for A[i*n]
    movq    %rax, %rcx
    mulq    %r12
    salq    $3, %rcx
    leaq    (%r13,%rcx), %r11   # row pointer

    xorl    %ecx, %ecx          # j = 0
.L_p4_j:
    cmpq    %r12, %rcx
    jge     .L_p4_add

    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rcx
    jmp     .L_p4_j
.L_p4_add:
    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm1
    movsd   (%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15,%rax,8)

    incq    %rax
    jmp     .L_p4_i
.L_end:
    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
