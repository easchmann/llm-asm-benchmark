    .text
    .globl gemver

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # Stack after pushes: [rsp+48] = u2, [rsp+56] = v2, [rsp+64] = w,
    #                     [rsp+72] = x, [rsp+80] = y, [rsp+88] = z

    # Save alpha/beta on stack
    vmovsd  %xmm0, -8(%rsp)   # alpha
    vmovsd  %xmm1, -16(%rsp)  # beta

    # Move pointers to callee-saved registers
    movq    %rcx, %rbx        # A
    movq    %r8,  %rbp        # u1
    movq    %r9,  %r12        # v1
    movq    48(%rsp), %r13    # u2
    movq    56(%rsp), %r14    # v2
    movq    64(%rsp), %r15    # w
    movq    72(%rsp), %r10    # x
    movq    80(%rsp), %r11    # y
    # z is at 88(%rsp) – load later

    # ============ PHASE 1: A = A + u1*v1^T + u2*v2^T ============
    # rdi = n, rbx = A, rbp = u1, r12 = v1, r13 = u2, r14 = v2
    xorl    %r8d, %r8d        # i = 0
L1_outer:
    cmpq    %r8, %rdi
    jge     L1_done

    # Compute A_row = A + i*n
    movq    %rdi, %rax
    imulq   %r8, %rax
    leaq    (%rbx,%rax,8), %rcx   # rcx = &A[i*n]

    # Load u1[i], u2[i] and broadcast
    vmovsd  (%rbp,%r8,8), %xmm2   # u1[i]
    vmovsd  (%r13,%r8,8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    # Vector loop: j = 0 to n-4 step 4
    xorl    %r9d, %r9d        # j = 0
    movq    %rdi, %rax
    andq    $-4, %rax         # vector_end = n & ~3
    cmpq    %rax, %r9
    jge     L1_scalar

L1_vec:
    vmovupd (%r12,%r9,8), %ymm4      # v1[j..j+3]
    vmovupd (%r14,%r9,8), %ymm5      # v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm6      # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm7      # u2[i]*v2
    vaddpd  %ymm6, %ymm7, %ymm6      # u1*v1 + u2*v2
    vmovupd (%rcx,%r9,8), %ymm7      # A[i*n+j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      L1_vec

L1_scalar:
    # Handle remainder
    cmpq    %rdi, %r9
    jge     L1_next_i
L1_scalar_loop:
    vmovsd  (%r12,%r9,8), %xmm4
    vmovsd  (%r14,%r9,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm6
    vmulsd  %xmm3, %xmm5, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  (%rcx,%r9,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rdi, %r9
    jl      L1_scalar_loop

L1_next_i:
    incq    %r8
    jmp     L1_outer
L1_done:

    # ============ PHASE 2: x = x + beta * A^T * y + z ============
    # rbx = A, r10 = x, r11 = y
    movq    88(%rsp), %r12    # z (reuse r12; v1 no longer needed)
    vmovsd  -16(%rsp), %xmm9  # beta

    xorl    %r8d, %r8d        # i = 0
L2_outer:
    cmpq    %r8, %rdi
    jge     L2_done

    # Compute dot product sum = sum_j A[j*n + i] * y[j]
    vxorpd  %xmm2, %xmm2, %xmm2   # sum = 0.0
    xorl    %r9d, %r9d            # j = 0

L2_inner:
    # Address A[j*n + i] = A + (j*n + i)*8
    movq    %rdi, %rax
    imulq   %r9, %rax             # j*n
    addq    %r8, %rax             # + i
    vmovsd  (%rbx,%rax,8), %xmm3  # A[j*n+i]
    vmovsd  (%r11,%r9,8), %xmm4   # y[j]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   # sum += A*y

    incq    %r9
    cmpq    %rdi, %r9
    jl      L2_inner

    # x[i] += beta * sum + z[i]
    vmulsd  %xmm9, %xmm2, %xmm2   # beta*sum
    vmovsd  (%r12,%r8,8), %xmm3   # z[i]
    vaddsd  %xmm2, %xmm3, %xmm3   # beta*sum + z[i]
    vmovsd  (%r10,%r8,8), %xmm4   # x[i]
    vaddsd  %xmm3, %xmm4, %xmm4   # x[i] + ...
    vmovsd  %xmm4, (%r10,%r8,8)

    incq    %r8
    jmp     L2_outer
L2_done:

    # ============ PHASE 3: w = w + alpha * A * x ============
    # rbx = A, r10 = x, r15 = w
    vmovsd  -8(%rsp), %xmm8   # alpha

    xorl    %r8d, %r8d        # i = 0
L3_outer:
    cmpq    %r8, %rdi
    jge     L3_done

    # Compute A_row = A + i*n
    movq    %rdi, %rax
    imulq   %r8, %rax
    leaq    (%rbx,%rax,8), %rcx    # rcx = &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2    # vector sum = [0,0,0,0]
    xorl    %r9d, %r9d             # j = 0
    movq    %rdi, %rax
    andq    $-4, %rax              # vector_end

    cmpq    %rax, %r9
    jge     L3_scalar

L3_vec:
    vmovupd (%rcx,%r9,8), %ymm4      # A[i*n+j..j+3]
    vmovupd (%r10,%r9,8), %ymm5      # x[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      L3_vec

    # Reduce ymm2 to scalar sum in xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2[0] now has sum

L3_scalar:
    # Handle remainder
    cmpq    %rdi, %r9
    jge     L3_update
L3_scalar_loop:
    vmovsd  (%rcx,%r9,8), %xmm3
    vmovsd  (%r10,%r9,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r9
    cmpq    %rdi, %r9
    jl      L3_scalar_loop

L3_update:
    # w[i] += alpha * sum
    vmulsd  %xmm8, %xmm2, %xmm2    # alpha*sum
    vmovsd  (%r15,%r8,8), %xmm3    # w[i]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r8,8)

    incq    %r8
    jmp     L3_outer
L3_done:

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
