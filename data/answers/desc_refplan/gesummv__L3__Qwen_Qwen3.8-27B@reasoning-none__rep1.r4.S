    .text
    .globl gesummv
    .type  gesummv, @function
    .p2align 4

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # System V calling convention:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    # xmm0 = alpha
    # xmm1 = beta

    # Save callee-saved registers we'll use
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi          # r12 = n
    mov    r14, rsi          # r14 = A
    mov    r15, rdx          # r15 = B
    mov    rbx, rcx          # rbx = tmp (not really needed but keep track)
    mov    r13, r8           # r13 = x
    # r9 = y

    test   r12, r12
    jle    .Ldone

    # Precompute row stride: n * 8 bytes
    mov    rax, r12
    imul   rax, rax, 8       # rax = n * 8

    xor    rdi, rdi          # rdi = row index i = 0

.Lrow_loop:
    # r14 points to start of row i of A
    # r15 points to start of row i of B

    # Initialize accumulators to zero
    vpxor    ymm2, ymm2, ymm2   # ymm2 = 0 (accum for A*x)
    vpxor    ymm3, ymm3, ymm3   # ymm3 = 0 (accum for B*x)

    # Vector part: process 4 doubles at a time
    mov    rax, r12
    and    rax, -4             # rax = n & ~3 (largest multiple of 4 <= n)

    # j = 0
    xor    rsi, rsi            # rsi = column index j (in elements)

    cmp    rsi, rax
    jge    .Lscalar_part

.Lvec_loop:
    # Load A[i][j..j+3] and x[j..j+3], multiply, add to ymm2
    vmovupd  ymm4, [r14 + rsi*8]
    vmovupd  ymm5, [r13 + rsi*8]
    vmulpd   ymm5, ymm4, ymm5
    vaddpd   ymm2, ymm2, ymm5

    # Load B[i][j..j+3] and x[j..j+3], multiply, add to ymm3
    vmovupd  ymm4, [r15 + rsi*8]
    vmovupd  ymm5, [r13 + rsi*8]
    vmulpd   ymm5, ymm4, ymm5
    vaddpd   ymm3, ymm3, ymm5

    add    rsi, 4
    cmp    rsi, rax
    jl     .Lvec_loop

.Lscalar_part:
    # Handle remaining elements if n not multiple of 4
    cmp    rsi, r12
    jge    .Lreduce

.Lscalar_loop:
    # A[i][j] * x[j]
    movsd    xmm4, [r14 + rsi*8]
    movsd    xmm5, [r13 + rsi*8]
    mulsd    xmm5, xmm4, xmm5
    vaddpd   ymm2, ymm2, xmm5

    # B[i][j] * x[j]
    movsd    xmm4, [r15 + rsi*8]
    movsd    xmm5, [r13 + rsi*8]
    mulsd    xmm5, xmm4, xmm5
    vaddpd   ymm3, ymm3, xmm5

    add    rsi, 1
    cmp    rsi, r12
    jl     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (A*x sum) to scalar in xmm4
    vextractf128  xmm5, ymm2, 1      # upper 128 bits
    vaddpd        xmm5, xmm2, xmm5   # lane0 + lane1
    vshufpd       xmm6, xmm5, xmm5, 1  # swap halves: [d3, d2, d1, d0] -> [d1, d0, d3, d2]
    vaddsd        xmm4, xmm5, xmm6   # sum of all 4 (well, d0+d1 + d2+d3)

    # Reduce ymm3 (B*x sum) to scalar in xmm5
    vextractf128  xmm6, ymm3, 1
    vaddpd        xmm6, xmm3, xmm6
    vshufpd       xmm6, xmm6, xmm6, 1
    vaddsd        xmm5, xmm6, xmm6

    # y[i] = alpha * sum_A + beta * sum_B
    mulsd    xmm4, xmm0, xmm4      # alpha * sum_A
    mulsd    xmm5, xmm1, xmm5      # beta * sum_B
    addsd    xmm4, xmm4, xmm5      # alpha*sum_A + beta*sum_B

    # Store to y[i]
    movsd    [r9 + rdi*8], xmm4

    # Also store sum_A to tmp[i] (optional, but spec says tmp is scratch)
    # Actually spec says tmp may be used as scratch, final contents not checked.
    # We don't need to store to tmp. Skip.

    # Advance to next row
    add    r14, rax*0              # no, rax was overwritten
    # We need row stride. Let me recompute or keep it.

.Lrow_advance:
    # Recompute row stride for next row
    mov    rax, r12
    imul   rax, rax, 8
    add    r14, rax
    add    r15, rax

    inc    rdi
    cmp    rdi, r12
    jl     .Lrow_loop

.Ldone:
    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret
    .size gesummv, .-gesummv
