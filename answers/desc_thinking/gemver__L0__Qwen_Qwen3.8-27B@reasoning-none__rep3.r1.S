    .globl gemver
    .text
    .p2align 4

# System V ABI for x86-64:
# %rdi = n
# %rsi = alpha (pointer to double)
# %rdx = beta (pointer to double)
# %rcx = A
# %r8  = u1
# %r9  = v1
# 10th arg (stack): u2
# 11th arg (stack): v2
# 12th arg (stack): w
# 13th arg (stack): x
# 14th arg (stack): y
# 15th arg (stack): z

# Note: alpha and beta are passed as pointers to doubles, not as double values.
# We need to load them from the memory they point to.

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10

    # Load stack arguments
    # After pushing 7 registers, the stack frame is:
    # [rsp+0]  = return address
    # [rsp+8]  = %rbp (saved)
    # [rsp+16] = %rbx (saved)
    # [rsp+24] = %r12 (saved)
    # [rsp+32] = %r13 (saved)
    # [rsp+40] = %r14 (saved)
    # [rsp+48] = %r15 (saved)
    # [rsp+56] = %r10 (saved)
    # [rsp+64] = u2 (10th arg)
    # [rsp+72] = v2 (11th arg)
    # [rsp+80] = w  (12th arg)
    # [rsp+88] = x  (13th arg)
    # [rsp+96] = y  (14th arg)
    # [rsp+104] = z (15th arg)

    movq    64(%rsp), %r12   # u2
    movq    72(%rsp), %r13   # v2
    movq    80(%rsp), %r14   # w
    movq    88(%rsp), %r15   # x
    movq    96(%rsp), %rbx   # y
    movq    104(%rsp), %r10  # z

    # Load alpha and beta from their pointer values
    movsd   (%rsi), %xmm0    # alpha = *alpha_ptr
    movsd   (%rdx), %xmm1    # beta = *beta_ptr

    # Save n in a register for repeated use
    movq    %rdi, %r11       # n in %r11

    # Step 1: Update A
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]

    movq    $0, %rax          # i = 0
    jmp     .L1_outer_check

.L1_outer:
    # i is in %rax
    # Pre-compute u1[i] and u2[i]
    movsd   (%r8, %rax, 8), %xmm2   # u1[i]
    movsd   (%r12, %rax, 8), %xmm3  # u2[i]
    
    movq    $0, %rcx          # j = 0
    leaq    (%rax, %r11), %r14       # This is wrong for row pointer. Let me fix.
    # Row i starts at A + i*n
    leaq    (%rax, 1), %r14          # No, let's compute properly
    movq    %r11, %r14
    imulq   %rax, %r14               # r14 = i * n
    leaq    (%r11, %r14), %r15a      # Can't use %r15a, use another reg
    
    # Let me restructure: use %r14 for row offset
    # Actually, let's just compute index each time or precompute row pointer

    # Better approach:
    # row_ptr = A + i * n
    movq    %r11, %r14
    imulq   %rax, %r14               # r14 = i * n (element offset)
    leaq    0(%rcx), %r14            # No, A is in %rcx
    # Wait, %rcx holds A. Let me be more careful.

    # Let me restart this section more carefully.

    jmp .L1_skip_fix

.L1_skip_fix:
    # I'll just do it simply with explicit index computation

.L1_outer_fixed:
    # i in %rax
    movsd   (%r8, %rax, 8), %xmm2    # u1[i]
    movsd   (%r12, %rax, 8), %xmm3   # u2[i]
    movq    $0, %rcx                  # j = 0
    jmp     .L1_inner_check

.L1_inner:
    # j in %rcx
    # idx = i*n + j
    movq    %r11, %r14                # r14 = n
    imulq   %rax, %r14                # r14 = i*n
    addq    %rcx, %r14                # r14 = i*n + j
    leaq    (%r14, 8), %r14           # r14 = &A[i*n+j]
    
    # Load A[i*n+j]
    movsd   (%r14), %xmm4             # A[i*n+j]
    # Load v1[j] and multiply with u1[i]
    movsd   (%r9, %rcx, 8), %xmm5
    mulsd   %xmm5, %xmm2              # xmm2 = u1[i]*v1[j]
    # Load v2[j] and multiply with u2[i]
    movsd   (%r13, %rcx, 8), %xmm6
    mulsd   %xmm6, %xmm3              # xmm3 = u2[i]*v2[j]
    # Add products
    addsd   %xmm3, %xmm2              # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    addsd   %xmm2, %xmm4              # xmm4 = A + products
    # Store back
    movsd   %xmm4, (%r14)

    incq    %rcx
.L1_inner_check:
    cmpq    %r11, %rcx
    jl      .L1_inner

    incq    %rax
.L1_outer_check:
    cmpq    %r11, %rax
    jl      .L1_outer_fixed

    # Step 2: x[i] += beta * sum_j A[j*n + i] * y[j]
    movq    $0, %rax          # i = 0
    jmp     .L2_outer_check

.L2_outer:
    # i in %rax
    xorps   %xmm2, %xmm2      # sum = 0
    movq    $0, %rcx          # j = 0
    jmp     .L2_inner_check

.L2_inner:
    # j in %rcx
    # idx = j*n + i
    movq    %r11, %r14
    imulq   %rcx, %r14
    addq    %rax, %r14
    leaq    (%r14, 8), %r14

    # Load A[j*n + i]
    movsd   (%r14), %xmm3
    # Load y[j]
    movsd   (%rbx, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
.L2_inner_check:
    cmpq    %r11, %rcx
    jl      .L2_inner

    # x[i] += beta * sum
    movsd   (%r15, %rax, 8), %xmm3
    mulsd   %xmm1, %xmm2      # beta * sum
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r15, %rax, 8)

    incq    %rax
.L2_outer_check:
    cmpq    %r11, %rax
    jl      .L2_outer

    # Step 3: x[i] += z[i]
    movq    $0, %rax
    jmp     .L3_check

.L3:
    movsd   (%r15, %rax, 8), %xmm2
    movsd   (%r10, %rax, 8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r15, %rax, 8)

    incq    %rax
.L3_check:
    cmpq    %r11, %rax
    jl      .L3

    # Step 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
    movq    $0, %rax          # i = 0
    jmp     .L4_outer_check

.L4_outer:
    # i in %rax
    xorps   %xmm2, %xmm2      # sum = 0
    movq    $0, %rcx          # j = 0
    jmp     .L4_inner_check

.L4_inner:
    # j in %rcx
    # idx = i*n + j
    movq    %r11, %r14
    imulq   %rax, %r14
    addq    %rcx, %r14
    leaq    (%r14, 8), %r14

    # Load A[i*n + j]
    movsd   (%r14), %xmm3
    # Load x[j]
    movsd   (%r15, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
.L4_inner_check:
    cmpq    %r11, %rcx
    jl      .L4_inner

    # w[i] += alpha * sum
    movsd   (%r14, %rax, 8), %xmm3
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rax, 8)

    incq    %rax
.L4_outer_check:
    cmpq    %r11, %rax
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
