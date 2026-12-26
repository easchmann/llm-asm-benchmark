.text
.globl gemver
.type gemver, @function
.p2align 4

# System V AMD64 ABI:
# %rdi: n
# %xmm0: alpha
# %xmm1: beta
# %rcx: A
# %r8:  u1
# %r9:  v1
# 16(%rsp): u2
# 24(%rsp): v2
# 32(%rsp): w
# 40(%rsp): x
# 48(%rsp): y
# 56(%rsp): z

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save n
    movq    %rdi, %r15          # r15 = n

    # Save pointers to callee-saved registers
    movq    %rcx, %r12          # r12 = A
    movq    %r8,  %r13          # r13 = u1
    movq    %r9,  %r14          # r14 = v1
    # r15 = n already set

    # Save alpha and beta to local stack slots
    # Stack layout after subq $32:
    # (%rsp): alpha
    # 8(%rsp): beta
    # 16(%rsp): u2
    # 24(%rsp): v2
    # 32(%rsp): w
    # 40(%rsp): x
    # 48(%rsp): y
    # 56(%rsp): z
    # 64(%rsp): [pushed r15]
    # 72(%rsp): [pushed r14]
    # 80(%rsp): [pushed r13]
    # 88(%rsp): [pushed r12]
    # 96(%rsp): [pushed rbx]
    # 104(%rsp): ret addr
    # 112(%rsp): u2 (original)
    # 120(%rsp): v2 (original)
    # 128(%rsp): w (original)
    # 136(%rsp): x (original)
    # 144(%rsp): y (original)
    # 152(%rsp): z (original)

    movsd   %xmm0, (%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Load u2 and v2 from original stack positions
    movq    112(%rsp), %rbx     # rbx = u2
    movq    120(%rsp), %r11     # r11 = v2 (using r11 as it's volatile)

    testq   %r15, %r15
    jz      .Lend

    # ==================== Phase 1: Update A ====================
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorl    %eax, %eax          # i = 0

.p1_outer:
    # Load u1[i] and u2[i]
    movsd   (%r13, %rax, 8), %xmm0   # u1[i]
    movsd   (%rbx, %rax, 8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm0        # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1        # broadcast u2[i]

    # Compute A row base: A + i*n*8
    movq    %rax, %r9
    imulq   %r15, %r9
    salq    $3, %r9               # r9 = i*n*8
    leaq    (%r12, %r9), %rcx     # rcx = A + i*n*8

    # Inner vector loop over j
    movq    %r15, %r9
    shrq    $2, %r9               # r9 = n/4
    testq   %r9, %r9
    jz      .p1_rem

    xorl    %edx, %edx            # byte offset = 0

.p1_vec:
    vmovupd (%r14, %rdx), %ymm2   # v1[j..j+3]
    vmovupd (%r11, %rdx), %ymm3   # v2[j..j+3]
    vmovupd (%rcx, %rdx), %ymm4   # A[i*n+j..j+3]

    vmulpd  %ymm0, %ymm2, %ymm2   # u1[i] * v1
    vmulpd  %ymm1, %ymm3, %ymm3   # u2[i] * v2
    vaddpd  %ymm2, %ymm3, %ymm3   # sum
    vaddpd  %ymm3, %ymm4, %ymm4   # A += sum
    vmovupd %ymm4, (%rcx, %rdx)

    addq    $32, %rdx
    decq    %r9
    jnz     .p1_vec

.p1_rem:
    # Scalar remainder
    movq    %r15, %r9
    shrq    $2, %r9
    salq    $2, %r9               # r9 = (n/4)*4 = start index

    movq    %r15, %r10            # limit = n

.p1_rem_loop:
    cmpq    %r10, %r9
    jge     .p1_next_i

    movsd   (%r14, %r9, 8), %xmm2  # v1[r9]
    movsd   (%r11, %r9, 8), %xmm3  # v2[r9]
    movsd   (%rcx, %r9, 8), %xmm4  # A[i*n + r9]

    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx, %r9, 8)

    incq    %r9
    jmp     .p1_rem_loop

.p1_next_i:
    incq    %rax
    cmpq    %r15, %rax
    jl      .p1_outer

    # ==================== Phase 2: Update x ====================
    # x[i] += beta * A[j*n+i] * y[j]
    # Vectorize over i. Outer j, inner i.

    movq    144(%rsp), %r8        # r8 = y
    movq    136(%rsp), %r9        # r9 = x
    movsd   8(%rsp), %xmm0        # beta

    xorl    %eax, %eax            # j = 0

.p2_outer:
    # Load y[j], compute beta * y[j]
    movsd   (%r8, %rax, 8), %xmm1   # y[j]
    mulsd   %xmm0, %xmm1             # beta * y[j]
    vbroadcastsd %xmm1, %ymm0        # broadcast

    # A row base for j: A + j*n*8
    movq    %rax, %r10
    imulq   %r15, %r10
    salq    $3, %r10
    leaq    (%r12, %r10), %rcx      # rcx = A + j*n*8

    # Inner vector loop over i
    movq    %r15, %r10
    shrq    $2, %r10                # n/4
    testq   %r10, %r10
    jz      .p2_rem

    xorl    %edx, %edx              # byte offset = 0

.p2_vec:
    vmovupd (%rcx, %rdx), %ymm1    # A[j*n + i..i+3]
    vmovupd (%r9, %rdx), %ymm2     # x[i..i+3]

    vmulpd  %ymm0, %ymm1, %ymm1   # beta_y * A
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rdx)

    addq    $32, %rdx
    decq    %r10
    jnz     .p2_vec

.p2_rem:
    # Scalar remainder
    movq    %r15, %r10
    shrq    $2, %r10
    salq    $2, %r10                # r10 = start index

    movq    %r15, %r11              # limit = n

.p2_rem_loop:
    cmpq    %r11, %r10
    jge     .p2_next_j

    movsd   (%rcx, %r10, 8), %xmm2 # A[j*n + r10]
    mulsd   %xmm1, %xmm2            # (beta*y[j]) * A
    movsd   (%r9, %r10, 8), %xmm3   # x[r10]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9, %r10, 8)

    incq    %r10
    jmp     .p2_rem_loop

.p2_next_j:
    incq    %rax
    cmpq    %r15, %rax
    jl      .p2_outer

    # ==================== Phase 3: x += z ====================
    movq    136(%rsp), %r8           # x
    movq    152(%rsp), %r9           # z

    movq    %r15, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .p3_rem

    xorl    %edx, %edx

.p3_vec:
    vmovupd (%r8, %rdx), %ymm0
    vmovupd (%r9, %rdx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rdx)

    addq    $32, %rdx
    decq    %r10
    jnz     .p3_vec

.p3_rem:
    # Scalar remainder
    movq    %r15, %r10
    shrq    $2, %r10
    salq    $2, %r10                # r10 = start index

    movq    %r15, %r11              # limit = n

.p3_rem_loop:
    cmpq    %r11, %r10
    jge     .phase4

    movsd   (%r9, %r10, 8), %xmm0   # z[r10]
    movsd   (%r8, %r10, 8), %xmm1   # x[r10]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8, %r10, 8)

    incq    %r10
    jmp     .p3_rem_loop

.phase4:
    # ==================== Phase 4: w += alpha * A * x ====================
    # w[i] += alpha * sum_j A[i][j] * x[j]
    movq    128(%rsp), %r8           # w
    movq    136(%rsp), %r9           # x
    movsd   (%rsp), %xmm0           # alpha

    xorl    %eax, %eax              # i = 0

.p4_outer:
    # A row base for i: A + i*n*8
    movq    %rax, %r10
    imulq   %r15, %r10
    salq    $3, %r10
    leaq    (%r12, %r10), %rcx      # A + i*n*8

    # Initialize vector accumulator to zero
    vpxor   %ymm1, %ymm1, %ymm1

    # Scalar accumulator for remainder
    xorps   %xmm2, %xmm2            # xmm2 = 0.0 (for scalar tail accumulation)

    # Inner vector loop over j (dot product)
    movq    %r15, %r10
    shrq    $2, %r10                # n/4
    testq   %r10, %r10
    jz      .p4_rem

    xorl    %edx, %edx              # byte offset = 0

.p4_vec:
    vmovupd (%rcx, %rdx), %ymm3     # A[i*n + j..j+3]
    vmovupd (%r9, %rdx), %ymm4      # x[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $32, %rdx
    decq    %r10
    jnz     .p4_vec

.p4_rem:
    # Scalar remainder for dot product
    movq    %r15, %r10
    shrq    $2, %r10
    salq    $2, %r10                # r10 = start index

    movq    %r15, %r11              # limit = n

.p4_rem_loop:
    cmpq    %r11, %r10
    jge     .p4_finish

    # acc_scalar += A[i][r10] * x[r10]
    movsd   (%rcx, %r10, 8), %xmm3
    movsd   (%r9, %r10, 8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %r10
    jmp     .p4_rem_loop

.p4_finish:
    # Combine vector accumulator (ymm1) and scalar accumulator (xmm2)
    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd      %xmm1, %xmm3, %xmm1
    movhlps     %xmm1, %xmm3
    vaddpd      %xmm1, %xmm3, %xmm1
    # %xmm1 now contains the sum of the 4 vector elements
    # Add scalar remainder
    addsd       %xmm2, %xmm1

    # Multiply by alpha
    mulsd       %xmm0, %xmm1

    # w[i] += result
    movsd       (%r8, %rax, 8), %xmm2
    addsd       %xmm1, %xmm2
    movsd       %xmm2, (%r8, %rax, 8)

.p4_next_i:
    incq    %rax
    cmpq    %r15, %rax
    jl      .p4_outer

.Lend:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
