    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack to 16 bytes

    # After 6 pushes + 8 bytes sub, the stack offsets for args are:
    # Original stack args (before prologue): w at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp)
    # After 6 pushes (48 bytes) + 8 sub = 56 bytes added, so:
    # w at 8+56=64(%rsp), x at 16+56=72(%rsp), y at 24+56=80(%rsp), z at 32+56=88(%rsp)

    # Save arguments
    movq    %rdi, %rbx             # n
    movq    %rsi, %r12             # A
    movq    %rdx, %r13             # u1
    movq    %rcx, %r14             # v1
    movq    %r8,  %r15             # u2
    movq    %r9,  %r10             # v2

    # Load stack arguments
    movq    64(%rsp), %r11         # w
    movq    72(%rsp), %rbp         # x
    movq    80(%rsp), %rdi         # y
    movq    88(%rsp), %r9          # z

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm10     # alpha (vector)
    vbroadcastsd %xmm1, %ymm11     # beta (vector)
    vmovapd %xmm0, %xmm12          # alpha (scalar)
    vmovapd %xmm1, %xmm13          # beta (scalar)

    # ============ Phase 1: Update A matrix ============
    xorq    %rcx, %rcx             # i = 0
.L1_outer:
    cmpq    %rbx, %rcx
    jge     .L1_done

    # Load u1[i], u2[i]
    movsd   (%r13,%rcx,8), %xmm0   # u1[i]
    movsd   (%r15,%rcx,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm0      # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1      # broadcast u2[i]

    # Row base: A + i*n*8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax               # i*n*8
    leaq    (%r12,%rax), %rsi      # row pointer

    # Inner loop j = 0 step 4
    xorq    %rdx, %rdx             # j = 0

    # Check if n >= 4 for vector loop
    cmpq    $4, %rbx
    jl      .L1_scalar

.L1_vector:
    cmpq    %rbx, %rdx
    jge     .L1_remainder_check

    # Load A[j..j+3]
    vmovupd (%rsi,%rdx,8), %ymm2

    # Load v1[j..j+3] and multiply by u1[i]
    vmovupd (%r14,%rdx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    # Load v2[j..j+3] and multiply by u2[i]
    vmovupd (%r10,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4

    # Add and store
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_vector

.L1_remainder_check:
    cmpq    %rbx, %rdx
    jge     .L1_next_i

.L1_scalar:
    # Scalar remainder loop
    cmpq    %rbx, %rdx
    jge     .L1_next_i

    movsd   (%rsi,%rdx,8), %xmm2
    movsd   (%r14,%rdx,8), %xmm3
    mulsd   %xmm0, %xmm3           # u1[i]*v1[j]
    movsd   (%r10,%rdx,8), %xmm4
    mulsd   %xmm1, %xmm4           # u2[i]*v2[j]
    addsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .L1_scalar

.L1_next_i:
    incq    %rcx
    jmp     .L1_outer

.L1_done:

    # ============ Phase 2: Update x vector ============
    # x[i] += beta * sum_j (A[j][i] * y[j]) + z[i]
    xorq    %rcx, %rcx             # i = 0
.L2_outer:
    cmpq    %rbx, %rcx
    jge     .L2_done

    # Accumulate sum over j of A[j][i]*y[j] (scalar)
    vxorpd  %xmm14, %xmm14, %xmm14 # sum = 0
    xorq    %rdx, %rdx             # j = 0

.L2_loop:
    cmpq    %rbx, %rdx
    jge     .L2_done_sum

    # Column access: A[j*n + i] = A + (j*n+i)*8
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    movsd   (%r12,%rax), %xmm6     # A[j][i]
    movsd   (%rdi,%rdx,8), %xmm7   # y[j]
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm14          # sum += A[j][i]*y[j]
    incq    %rdx
    jmp     .L2_loop

.L2_done_sum:
    # x[i] = x[i] + beta * sum + z[i]
    movsd   (%rbp,%rcx,8), %xmm15  # x[i]
    mulsd   %xmm13, %xmm14         # beta * sum
    addsd   %xmm14, %xmm15
    addsd   (%r9,%rcx,8), %xmm15   # + z[i]
    movsd   %xmm15, (%rbp,%rcx,8)

    incq    %rcx
    jmp     .L2_outer

.L2_done:

    # ============ Phase 3: Update w vector ============
    # w[i] += alpha * sum_j (A[i][j] * x[j])
    xorq    %rcx, %rcx             # i = 0
.L3_outer:
    cmpq    %rbx, %rcx
    jge     .L3_done

    # Row base: A + i*n*8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rsi

    vxorpd  %ymm5, %ymm5, %ymm5    # 4 partial sums = 0
    xorq    %rdx, %rdx             # j = 0

    # Check if n >= 4 for vector loop
    cmpq    $4, %rbx
    jl      .L3_scalar

.L3_vector:
    cmpq    %rbx, %rdx
    jge     .L3_reduce

    vmovupd (%rsi,%rdx,8), %ymm6   # A[i][j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm7   # x[j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm8
    vaddpd  %ymm8, %ymm5, %ymm5
    addq    $4, %rdx
    jmp     .L3_vector

.L3_reduce:
    # Reduce 4 partial sums to scalar
    vextractf128 $1, %ymm5, %xmm9
    vaddpd  %xmm5, %xmm9, %xmm9
    vhaddpd %xmm9, %xmm9, %xmm9    # low 64 bits contain sum
    vmovapd %xmm9, %xmm14          # scalar sum

    # Handle remainder scalar
    jmp     .L3_scale

.L3_scalar:
    cmpq    %rbx, %rdx
    jge     .L3_scale

    movsd   (%rsi,%rdx,8), %xmm6
    movsd   (%rbp,%rdx,8), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm14
    incq    %rdx
    jmp     .L3_scalar

.L3_scale:
    # w[i] += alpha * sum
    movsd   (%r11,%rcx,8), %xmm15  # w[i]
    mulsd   %xmm12, %xmm14         # alpha * sum
    addsd   %xmm14, %xmm15
    movsd   %xmm15, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L3_outer

.L3_done:

    # ============ Cleanup and return ============
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
