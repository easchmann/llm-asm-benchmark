    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load stack args
    movq    48(%rsp), %r10              # w
    movq    56(%rsp), %r11              # x
    movq    64(%rsp), %rbx              # y
    movq    72(%rsp), %r12              # z

    # Save alpha, beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # r13 = n*8 (row stride)
    movq    %rdi, %r13
    shlq    $3, %r13

    # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
    xorl    %r14d, %r14d                # i
L1_i:
    cmpq    %rdi, %r14
    jge     L1_done

    # load u1[i], u2[i]
    movq    %r14, %rax
    shlq    $3, %rax
    vmovsd  (%rdx,%rax), %xmm10
    vmovsd  (%r8,%rax), %xmm11
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    # A row pointer
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %r15           # &A[i][0]

    xorl    %ecx, %ecx                  # j
L1_j:
    cmpq    %rdi, %rcx
    jge     L1_next_i

    movq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%rcx,%rax), %xmm12         # v1[j]
    vmovsd  (%r9,%rax), %xmm13          # v2[j]

    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    vmovsd  (%r15,%rax), %xmm14
    vfmadd231sd %xmm12, %xmm10, %xmm14  # A += u1*v1
    vfmadd231sd %xmm13, %xmm11, %xmm14  # A += u2*v2
    vmovsd  %xmm14, (%r15,%rax)

    incq    %rcx
    jmp     L1_j
L1_next_i:
    incq    %r14
    jmp     L1_i
L1_done:

    # ---------------- Step 2: x += beta * A^T * y ----------------
    # for each row r of A: x[c] += beta * y[r] * A[r][c]
    xorl    %r14d, %r14d                # r (row of A)
L2_r:
    cmpq    %rdi, %r14
    jge     L2_done

    # beta * y[r]
    movq    %r14, %rax
    shlq    $3, %rax
    vmovsd  (%rbx,%rax), %xmm10         # y[r]
    vmulsd  %xmm9, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm10

    # A row pointer
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %r15           # &A[r][0]

    xorl    %ecx, %ecx                  # c
L2_c:
    cmpq    %rdi, %rcx
    jge     L2_next_r

    movq    %rcx, %rax
    shlq    $3, %rax
    # x[c] += beta*y[r] * A[r][c]
    vmovsd  (%r15,%rax), %xmm11
    vmulpd  %ymm10, %ymm11, %ymm11      # scalar * scalar (using scalar ops anyway)
    vmovsd  (%r11,%rax), %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, (%r11,%rax)

    incq    %rcx
    jmp     L2_c
L2_next_r:
    incq    %r14
    jmp     L2_r
L2_done:

    # ---------------- Step 3: x += z ----------------
    xorl    %ecx, %ecx
L3:
    cmpq    %rdi, %rcx
    jge     L3_done
    movq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r11,%rax), %xmm10
    vmovsd  (%r12,%rax), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rax)
    incq    %rcx
    jmp     L3
L3_done:

    # ---------------- Step 4: w += alpha * A*x ----------------
    xorl    %r14d, %r14d                # i
L4_i:
    cmpq    %rdi, %r14
    jge     L4_done

    # A row pointer
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %r15           # &A[i][0]

    # dot = sum_j A[i][j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator
    xorl    %ecx, %ecx
L4_j:
    cmpq    %rdi, %rcx
    jge     L4_reduce

    movq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm1
    vmovsd  (%r11,%rax), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     L4_j
L4_reduce:
    # xmm0 = dot product
    # w[i] += alpha * dot
    vmovsd  %xmm0, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    movq    %r14, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r10,%rax)

    incq    %r14
    jmp     L4_i
L4_done:

    # Cleanup
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
