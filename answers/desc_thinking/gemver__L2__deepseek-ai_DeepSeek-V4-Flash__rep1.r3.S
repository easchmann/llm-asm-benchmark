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
    subq    $8, %rsp

    movq    %rdi, %r15        # n
    vmovsd  %xmm0, %xmm6      # alpha
    vmovsd  %xmm1, %xmm7      # beta

    movq    %rcx, %r12        # A
    movq    %r8, %r13         # u1
    movq    %r9, %r14         # v1
    movq    16(%rbp), %rbx    # u2
    movq    24(%rbp), %rcx    # v2
    movq    32(%rbp), %r8     # w
    movq    40(%rbp), %r9     # x
    movq    48(%rbp), %r10    # y
    movq    56(%rbp), %r11    # z

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq    %rax, %rax        # i = 0
.L1_outer:
    vmovsd  (%r13,%rax,8), %xmm0   # u1[i]
    vmovsd  (%rbx,%rax,8), %xmm2   # u2[i]
    vbroadcastsd %xmm0, %ymm8      # broadcast u1[i]
    vbroadcastsd %xmm2, %ymm9      # broadcast u2[i]

    xorq    %rdx, %rdx        # j = 0
.L1_inner:
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (%r12,%rcx,8), %rcx    # &A[i*n+j]

    vmovupd (%r14,%rdx,8), %ymm10  # v1[j:j+3]
    vmovupd (%rcx), %ymm11         # A[i*n+j:j+3]
    vmovupd (%rcx), %ymm12         # load for final store
    vmulpd  %ymm8, %ymm10, %ymm10  # u1[i]*v1[j:j+3]
    vaddpd  %ymm10, %ymm11, %ymm11

    vmovupd (%rcx), %ymm14         # A[i*n+j:j+3] for u2 term
    vmulpd  %ymm9, %ymm14, %ymm14  # u2[i]*v2[j:j+3]
    vaddpd  %ymm14, %ymm11, %ymm11

    vmovupd %ymm11, (%rcx)

    addq    $4, %rdx
    cmpq    %r15, %rdx
    jl      .L1_inner

    # Remainder for step 1
    cmpq    %r15, %rdx
    jge     .L1_done
.L1_rem:
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (%r12,%rcx,8), %rcx    # &A[i*n+j]

    vmovsd  (%r14,%rdx,8), %xmm1   # v1[j]
    vmulsd  %xmm0, %xmm1, %xmm1    # u1[i]*v1[j]
    vmovsd  (%rcx), %xmm3          # A[i*n+j]
    vaddsd  %xmm1, %xmm3, %xmm3    # A + u1*v1

    vmovsd  (%rbx,%rax,8), %xmm4   # u2[i]
    vmovsd  (%rcx), %xmm5          # v2[j] (since v2 is at offset 0? Actually v2 is at 24(%rbp))
    # We must use v2 pointer: it's in %rcx? No, %rcx was overwritten. So reload v2.
    movq    24(%rbp), %rsi         # v2
    vmulsd  %xmm4, (%rsi,%rdx,8), %xmm4  # u2[i]*v2[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)

    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L1_rem
.L1_done:
    incq    %rax
    cmpq    %r15, %rax
    jne     .L1_outer

    vzeroupper

    # Step 2: x = x + beta * A^T * y + z
    xorq    %rax, %rax        # i = 0
.L2_outer:
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L2_inner:
    movq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %rax, %rcx
    leaq    (%r12,%rcx,8), %rcx   # &A[j*n+i]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L2_inner

    vmulsd  %xmm7, %xmm0, %xmm0   # beta * sum
    vmovsd  (%r11,%rax,8), %xmm1  # z[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r9,%rax,8), %xmm2   # x[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jne     .L2_outer

    # Step 3: w = w + alpha * A * x
    xorq    %rax, %rax        # i = 0
.L3_outer:
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L3_inner:
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (%r12,%rcx,8), %rcx   # &A[i*n+j]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%r9,%rdx,8), %xmm2   # x[j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L3_inner

    vmulsd  %xmm6, %xmm0, %xmm0   # alpha * sum
    vmovsd  (%r8,%rax,8), %xmm1   # w[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jne     .L3_outer

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
