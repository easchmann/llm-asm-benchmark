    .globl gemver
    .text
    .p2align 4

# System V ABI for x86-64:
# %rdi = n
# %rsi = alpha
# %rdx = beta
# %rcx = A
# %r8  = u1
# %r9  = v1
# 10th arg (stack): u2
# 11th arg (stack): v2
# 12th arg (stack): w
# 13th arg (stack): x
# 14th arg (stack): y
# 15th arg (stack): z

# We'll load stack args into registers early.

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    64(%rsp), %r12   # u2
    movq    72(%rsp), %r13   # v2
    movq    80(%rsp), %r14   # w
    movq    88(%rsp), %r15   # x
    movq    96(%rsp), %rbx   # y
    movq    104(%rsp), %r10  # z

    # Save callee-saved registers
    pushq   %r10

    # Now registers:
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # %r12 = u2
    # %r13 = v2
    # %r14 = w
    # %r15 = x
    # %rbx = y
    # %r10 = z

    # Move alpha and beta to memory or keep in XMM registers
    # We'll need alpha and beta multiple times, so load into XMM registers
    movsd   (%rsi), %xmm0    # alpha
    movsd   (%rdx), %xmm1    # beta

    # Step 1: Update A
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]

    movq    $0, %rax          # i = 0
    jmp     .L1_outer_check

.L1_outer:
    # i is in %rax
    movq    %rax, %rbp
    movq    %rax, %rcx        # j = 0
    jmp     .L1_inner_check

.L1_inner:
    # j is in %rcx
    # index = i*n + j
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %rcx, %r11
    leaq    (%r11, 8), %r11   # pointer to A[i*n + j] since sizeof(double)=8

    # Load A[i*n+j]
    movsd   0(%r11), %xmm2
    # Load u1[i]
    movsd   (%r8, %rax, 8), %xmm3
    # Load v1[j]
    movsd   (%r9, %rcx, 8), %xmm4
    # Multiply
    mulsd   %xmm4, %xmm3
    # Load u2[i]
    movsd   (%r12, %rax, 8), %xmm5
    # Load v2[j]
    movsd   (%r13, %rcx, 8), %xmm6
    # Multiply
    mulsd   %xmm6, %xmm5
    # Add products
    addsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    # Store back
    movsd   %xmm2, 0(%r11)

    incq    %rcx
.L1_inner_check:
    cmpq    %rdi, %rcx
    jl      .L1_inner

    incq    %rax
.L1_outer_check:
    cmpq    %rdi, %rax
    jl      .L1_outer

    # Step 2: x[i] += beta * sum_j A[j*n + i] * y[j]
    # for i in 0..n-1:
    #   x[i] += beta * (sum over j of A[j*n + i] * y[j])

    movq    $0, %rax          # i = 0
    jmp     .L2_outer_check

.L2_outer:
    # i is in %rax
    # Compute sum = 0
    xorps   %xmm2, %xmm2      # sum = 0
    movq    $0, %rcx          # j = 0
    jmp     .L2_inner_check

.L2_inner:
    # j is in %rcx
    # index = j*n + i
    movq    %rdi, %r11
    imulq   %rcx, %r11
    addq    %rax, %r11
    leaq    (%r11, 8), %r11

    # Load A[j*n + i]
    movsd   0(%r11), %xmm3
    # Load y[j]
    movsd   (%rbx, %rcx, 8), %xmm4
    # Multiply
    mulsd   %xmm4, %xmm3
    # Add to sum
    addsd   %xmm3, %xmm2

    incq    %rcx
.L2_inner_check:
    cmpq    %rdi, %rcx
    jl      .L2_inner

    # x[i] += beta * sum
    # Load x[i]
    movsd   (%r15, %rax, 8), %xmm3
    # Multiply by beta
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    # Store back
    movsd   %xmm3, (%r15, %rax, 8)

    incq    %rax
.L2_outer_check:
    cmpq    %rdi, %rax
    jl      .L2_outer

    # Step 3: x[i] += z[i]
    movq    $0, %rax
    jmp     .L3_check

.L3:
    # Load x[i]
    movsd   (%r15, %rax, 8), %xmm2
    # Load z[i]
    movsd   (%r10, %rax, 8), %xmm3
    # Add
    addsd   %xmm3, %xmm2
    # Store
    movsd   %xmm2, (%r15, %rax, 8)

    incq    %rax
.L3_check:
    cmpq    %rdi, %rax
    jl      .L3

    # Step 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
    # for i in 0..n-1:
    #   w[i] += alpha * (sum over j of A[i*n + j] * x[j])

    movq    $0, %rax          # i = 0
    jmp     .L4_outer_check

.L4_outer:
    # i is in %rax
    xorps   %xmm2, %xmm2      # sum = 0
    movq    $0, %rcx          # j = 0
    jmp     .L4_inner_check

.L4_inner:
    # j is in %rcx
    # index = i*n + j
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %rcx, %r11
    leaq    (%r11, 8), %r11

    # Load A[i*n + j]
    movsd   0(%r11), %xmm3
    # Load x[j]
    movsd   (%r15, %rcx, 8), %xmm4
    # Multiply
    mulsd   %xmm4, %xmm3
    # Add to sum
    addsd   %xmm3, %xmm2

    incq    %rcx
.L4_inner_check:
    cmpq    %rdi, %rcx
    jl      .L4_inner

    # w[i] += alpha * sum
    movsd   (%r14, %rax, 8), %xmm3
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rax, 8)

    incq    %rax
.L4_outer_check:
    cmpq    %rdi, %rax
    jl      .L4_outer

    # Epilogue
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
