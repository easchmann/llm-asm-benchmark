    .text
    .globl gemver

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # stack alignment

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # Stack now: [rsp+16] = u2, [rsp+24] = v2, [rsp+32] = w,
    #            [rsp+40] = x, [rsp+48] = y, [rsp+56] = z

    # Save alpha/beta in callee-saved XMM registers
    vmovsd  %xmm0, -8(%rsp)    # alpha
    vmovsd  %xmm1, -16(%rsp)   # beta

    # Load stack arguments into registers
    movq    16(%rsp), %r10     # u2
    movq    24(%rsp), %r11     # v2
    movq    32(%rsp), %r12     # w
    movq    40(%rsp), %r13     # x
    movq    48(%rsp), %r14     # y
    movq    56(%rsp), %r15     # z

    # ============ PHASE 1: A = A + u1*v1^T + u2*v2^T ============
    # rdi = n, rcx = A, r8 = u1, r9 = v1, r10 = u2, r11 = v2
    xorl    %eax, %eax         # i = 0

L1_outer:
    cmpq    %rax, %rdi
    jge     L1_done

    # Compute A_row = A + i*n
    movq    %rdi, %rsi
    imulq   %rax, %rsi
    leaq    (%rcx,%rsi,8), %rbx   # rbx = &A[i*n]

    # Load u1[i] and u2[i]
    movsd   (%r8,%rax,8), %xmm8    # u1[i]
    movsd   (%r10,%rax,8), %xmm9   # u2[i]

    # Scalar inner loop over j
    xorl    %edx, %edx         # j = 0

L1_inner:
    cmpq    %rdx, %rdi
    jge     L1_next_i

    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%r9,%rdx,8), %xmm0    # v1[j]
    mulsd   %xmm8, %xmm0           # u1[i]*v1[j]
    movsd   (%r11,%rdx,8), %xmm1   # v2[j]
    mulsd   %xmm9, %xmm1           # u2[i]*v2[j]
    addsd   %xmm1, %xmm0           # u1*v1 + u2*v2
    movsd   (%rbx,%rdx,8), %xmm1   # A[i*n+j]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)

    incq    %rdx
    jmp     L1_inner

L1_next_i:
    incq    %rax
    jmp     L1_outer
L1_done:

    # ============ PHASE 2: x = x + beta * A^T * y + z ============
    # rcx = A, r13 = x, r14 = y, r15 = z
    movsd   -16(%rsp), %xmm10   # beta

    xorl    %eax, %eax          # i = 0

L2_outer:
    cmpq    %rax, %rdi
    jge     L2_done

    # Compute sum = sum_j A[j*n + i] * y[j]
    xorpd   %xmm11, %xmm11      # sum = 0.0
    xorl    %edx, %edx          # j = 0

L2_inner:
    cmpq    %rdx, %rdi
    jge     L2_next_i

    # Address A[j*n + i] = A + (j*n + i)*8
    movq    %rdi, %rsi
    imulq   %rdx, %rsi          # j*n
    addq    %rax, %rsi          # + i
    movsd   (%rcx,%rsi,8), %xmm0   # A[j*n+i]
    movsd   (%r14,%rdx,8), %xmm1   # y[j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm11       # sum += A*y

    incq    %rdx
    jmp     L2_inner

L2_next_i:
    # x[i] = x[i] + beta*sum + z[i]
    movsd   -16(%rsp), %xmm0    # beta
    mulsd   %xmm11, %xmm0       # beta*sum
    movsd   (%r15,%rax,8), %xmm1 # z[i]
    addsd   %xmm0, %xmm1        # beta*sum + z[i]
    movsd   (%r13,%rax,8), %xmm0 # x[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)

    incq    %rax
    jmp     L2_outer
L2_done:

    # ============ PHASE 3: w = w + alpha * A * x ============
    # rcx = A, r13 = x, r12 = w
    movsd   -8(%rsp), %xmm10    # alpha

    xorl    %eax, %eax          # i = 0

L3_outer:
    cmpq    %rax, %rdi
    jge     L3_done

    # Compute A_row = A + i*n
    movq    %rdi, %rsi
    imulq   %rax, %rsi
    leaq    (%rcx,%rsi,8), %rbx   # rbx = &A[i*n]

    # Compute sum = sum_j A[i*n+j] * x[j]
    xorpd   %xmm11, %xmm11      # sum = 0.0
    xorl    %edx, %edx          # j = 0

L3_inner:
    cmpq    %rdx, %rdi
    jge     L3_next_i

    # sum += A[i*n+j] * x[j]
    movsd   (%rbx,%rdx,8), %xmm0   # A[i*n+j]
    movsd   (%r13,%rdx,8), %xmm1   # x[j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm11          # sum += A*x

    incq    %rdx
    jmp     L3_inner

L3_next_i:
    # w[i] = w[i] + alpha*sum
    movsd   -8(%rsp), %xmm0     # alpha
    mulsd   %xmm11, %xmm0       # alpha*sum
    movsd   (%r12,%rax,8), %xmm1 # w[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12,%rax,8)

    incq    %rax
    jmp     L3_outer
L3_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
