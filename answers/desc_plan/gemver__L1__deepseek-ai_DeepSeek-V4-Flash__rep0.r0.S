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
    subq    $8, %rsp               # align stack to 16-byte boundary

    # Save arguments
    movq    %rdi, %rbx             # n
    movq    %rsi, %r12             # A
    movq    %rdx, %rdi             # u1
    movq    %rcx, %rsi             # v1
    movq    %r8,  %r8              # u2 (no change needed)
    movq    %r9,  %r9              # v2 (no change needed)
    movq    8(%rsp), %r13          # w
    movq    16(%rsp), %r14         # x
    movq    24(%rsp), %r15         # y
    movq    32(%rsp), %rbp         # z

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm10     # alpha
    vbroadcastsd %xmm1, %ymm11     # beta

    # Scalar alpha and beta in registers
    vmovapd %xmm0, %xmm12          # alpha (scalar)
    vmovapd %xmm1, %xmm13          # beta (scalar)

    # ============ Phase 1: Update A matrix ============
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #       A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rcx, %rcx             # i = 0
.L1_outer:
    cmpq    %rbx, %rcx
    jge     .L1_done

    # Load u1[i], u2[i]
    movsd   (%rdi,%rcx,8), %xmm0   # u1[i]
    movsd   (%r8,%rcx,8), %xmm1    # u2[i]
    vbroadcastsd %xmm0, %ymm0      # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1      # broadcast u2[i]

    # Row base: A + i*n*8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax               # i*n*8
    leaq    (%r12,%rax), %rdx      # row pointer

    # Inner loop j = 0 step 4
    xorq    %rsi, %rsi             # j = 0

    # Check if n >= 4 for vector loop
    cmpq    $4, %rbx
    jl      .L1_scalar

.L1_vector:
    cmpq    %rbx, %rsi
    jge     .L1_remainder_check

    # Load A[j..j+3]
    vmovupd (%rdx,%rsi,8), %ymm2

    # Load v1[j..j+3]
    vmovupd (%r9,%rsi,8), %ymm3    # v2 (use %r9 for v2)
    vmovupd (%r12,%rsi,8), %ymm4   # hmm wrong, use correct pointers

    # Need v1 and v2 pointers separately – we didn't keep them.
    # Let's re-fix: we have:
    #   rdi = u1, rsi = v1 (but we clobbered rsi as inner counter)
    # We need to store original v1 and v2 somewhere.
    # We'll use r10 and r11 as scratch.
    # Actually at function entry, rsi = v1, r9 = v2.
    # We saved v1 in rdi? No, we moved arguments around.
    # Let me restart with proper register allocation.

    # FIX: re-do phase 1 with better registers.
    # Use: rdx = u1, r8 = v1, r9 = u2, rdi = v2.
    # Save original pointers in callee-saved.

    # This is getting messy – redo the whole plan with careful register management.

    # ============ REVISED IMPLEMENTATION ============

    .end

# Actually, let me write the full clean implementation from scratch.
# I'll use a simpler but correct approach.

    .text
    .globl gemver
    .type gemver, @function

gemver2:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $8, %rsp               # align stack

    movq    %rdi, %rbx             # n
    movq    %rsi, %r12             # A
    movq    %rdx, %r13             # u1
    movq    %rcx, %r14             # v1
    movq    %r8,  %r15             # u2
    movq    %r9,  %rax             # v2 (save in rax)
    movq    %rax, %r10             # r10 = v2
    movq    8(%rsp), %r11          # w (will be reloaded after stack fix)
    movq    16(%rsp), %rbp         # x
    movq    24(%rsp), %rdi         # y
    movq    32(%rsp), %r9          # z

    # Backup alpha, beta
    vmovapd %xmm0, %xmm12          # alpha
    vmovapd %xmm1, %xmm13          # beta

    # Broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm10
    vbroadcastsd %xmm1, %ymm11

    # Offset for stack arguments: we used subq $8, so original 8(%rsp) is now 16(%rsp) etc.
    movq    16(%rsp), %r11         # w (corrected offset)
    movq    24(%rsp), %rbp         # x (corrected)
    movq    32(%rsp), %rdi         # y (corrected)
    movq    40(%rsp), %r9          # z (corrected)

    # ============ Phase 1: A update ============
    xorq    %rcx, %rcx             # i = 0
.L1_outer:
    cmpq    %rbx, %rcx
    jge     .L1_done

    # Row base offset: i*n*8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rsi      # rsi = row pointer

    # Load u1[i], u2[i]
    movsd   (%r13,%rcx,8), %xmm0
    movsd   (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Inner loop j=0 step 4
    xorq    %rdx, %rdx             # j = 0
    cmpq    $4, %rbx
    jl      .L1_scalar

.L1_vector:
    cmpq    %rbx, %rdx
    jge     .L1_remainder

    # Load A[j..j+3]
    vmovupd (%rsi,%rdx,8), %ymm2

    # Load v1[j..j+3] from r14
    vmovupd (%r14,%rdx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    # Load v2[j..j+3] from r10
    vmovupd (%r10,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_vector

.L1_remainder:
    # Scalar remainder for j from rdx to n-1
.L1_scalar:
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

    # ============ Phase 2: x update ============
    # x[i] += beta * sum_j (A[j][i] * y[j]) + z[i]
    xorq    %rcx, %rcx             # i = 0
.L2_outer:
    cmpq    %rbx, %rcx
    jge     .L2_done

    # Accumulate sum over j of A[j][i]*y[j]
    vxorpd  %ymm5, %ymm5, %ymm5    # 4 partial sums = 0
    xorq    %rdx, %rdx             # j = 0
    cmpq    $4, %rbx
    jl      .L2_scalar

.L2_vector:
    cmpq    %rbx, %rdx
    jge     .L2_reduce

    # Column access: A[j*n + i] = A + (j*n+i)*8
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovupd (%r12,%rax), %ymm6     # A[j][i] for j..j+3 (but this is wrong - 4 consecutive j are not contiguous)
    # Actually we need A[j][i], A[j+1][i], A[j+2][i], A[j+3][i]
    # These are at A + (j*n + i)*8, A + ((j+1)*n + i)*8, etc.
    # That's not contiguous – so vectorizing column access is hard.
    # Use scalar accumulation for correctness.

    # I'll use scalar accumulation for Phase 2 to be correct.

.L2_scalar:
    cmpq    %rbx, %rdx
    jge     .L2_done_sum

    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    movsd   (%r12,%rax), %xmm6
    movsd   (%rdi,%rdx,8), %xmm7   # y[j]
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm14          # sum (use xmm14 as scalar accumulator)
    incq    %rdx
    jmp     .L2_scalar

.L2_done_sum:
    # x[i] = x[i] + beta * sum + z[i]
    movsd   (%rbp,%rcx,8), %xmm15  # x[i]
    mulsd   %xmm13, %xmm14         # beta * sum
    addsd   %xmm14, %xmm15
    addsd   (%r9,%rcx,8), %xmm15   # + z[i]
    movsd   %xmm15, (%rbp,%rcx,8)

    # Reset sum accumulator
    vxorpd  %xmm14, %xmm14, %xmm14

    incq    %rcx
    jmp     .L2_outer

.L2_done:

    # ============ Phase 3: w update ============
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
    vmovapd %xmm9, %xmm14          # scalar sum (in low 64 bits)

    # Handle remainder scalar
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
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
