.section .text
.align 16
.globl gesummv
.type gesummv, @function
gesummv:
    # ---------------------------------------------------------
    # Prologue: Stack frame & callee-saved register save
    # ---------------------------------------------------------
    pushq   %rbp
    movq    %rsp, %rbp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack is 16-byte aligned here (6 pushes = 48 bytes).
    # Reserve 24 bytes for saved n, B_base, tmp_base.
    subq    $24, %rsp

    # ---------------------------------------------------------
    # Argument assignment (System V AMD64 ABI)
    # rdi = n,          rsi = alpha (xmm0), rdx = beta (xmm1)
    # rcx = A,          r8  = B,            r9  = tmp
    # Stack: 16(%rbp) = x, 24(%rbp) = y
    # ---------------------------------------------------------
    movq    %rdi, %r12        # r12 = n (row counter)
    movq    %rcx, %r13        # r13 = A (current row pointer)
    movq    %r8,  %r14        # r14 = B (current row pointer)
    movq    %r9,  %r15        # r15 = tmp (current element pointer)
    movq    16(%rbp), %rbx    # rbx = x (vector pointer)
    movq    24(%rbp), %rbp    # rbp = y (output vector pointer) -- overwrites frame pointer

    # Broadcast alpha, beta to YMM registers for vector FMA
    vbroadcastsd %xmm0, %ymm5     # ymm5 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm6     # ymm6 = [beta, beta, beta, beta]

    # Save values needed for Phase 2
    movq    %r12, 0(%rsp)         # save n
    movq    %r14, 8(%rsp)         # save B base address
    movq    %r15, 16(%rsp)        # save tmp base address

    testq   %r12, %r12
    jle     .L_phase1_done        # n >= 1 per spec, but be safe

# ==========================================================
# Phase 1: Compute tmp = A * x
# tmp[i] = dot(A_row_i, x)
# ==========================================================
.L_row_loop_1:
    # Zero accumulators for dot product (4 doubles each)
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = sum_A
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 unused in phase 1, keep zeroed

    movq    %r12, %rdi                # rdi = n (inner loop counter)
    movq    %r13, %rsi                # rsi = current row of A
    movq    %rbx, %rcx                # rcx = x

    # Prologue: align x to 32-byte boundary for aligned loads (optional, use unaligned)
    # We use unaligned loads (vmovupd) for simplicity and correctness on all addresses.
    # Skip scalar prologue, go straight to vector loop with remainder handling.

.L_vec_loop_1:
    cmpq    $4, %rdi
    jl      .L_epilogue_loop_1

    vmovupd (%rcx), %ymm2             # Load 4 x elements
    vmovupd (%rsi), %ymm3             # Load 4 A elements
    vmulpd  %ymm2, %ymm3, %ymm3       # ymm3 = A * x
    vaddpd  %ymm3, %ymm0, %ymm0       # Accumulate

    addq    $32, %rcx
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .L_vec_loop_1

.L_epilogue_loop_1:
    testq   %rdi, %rdi
    jz      .L_reduce_sums_1

    vmovsd  (%rcx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0       # Accumulate into low lane of ymm0
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %rdi
    jmp     .L_epilogue_loop_1

.L_reduce_sums_1:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vhaddpd %ymm0, %ymm0, %ymm0               # [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $1, %ymm0, %ymm0, %ymm2        # ymm2 low64 = a2+a3
    vaddsd  %xmm2, %xmm0, %xmm0               # xmm0 = sum_A

    # Store result to tmp
    vmovsd  %xmm0, (%r15)

    # Advance pointers to next row
    addq    $8, %r15                        # tmp++
    leaq    (%r13,%r12,8), %r13             # A += n * 8 (next row)
    # r14 (B) not used in phase 1, but advance it to keep consistent if needed? No, restore later.

    decq    %r12
    jnz     .L_row_loop_1

.L_phase1_done:
    # ---------------------------------------------------------
    # Phase 2: Compute y = alpha * tmp + beta * (B * x)
    # ---------------------------------------------------------
    # Restore saved values
    movq    0(%rsp), %r12           # n
    movq    8(%rsp), %r14           # B base address
    movq    16(%rsp), %r15          # tmp base address
    # rbx still holds x
    # rbp still holds y

    testq   %r12, %r12
    jle     .L_epilogue

.L_row_loop_2:
    # Load tmp[i] ( = (A*x)_i )
    vmovsd  (%r15), %xmm7           # xmm7 = tmp_i

    # Zero accumulator for B*x dot product
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = sum_B

    movq    %r12, %rdi              # rdi = n (inner loop counter)
    movq    %r14, %rsi              # rsi = current row of B
    movq    %rbx, %rcx              # rcx = x

.L_vec_loop_2:
    cmpq    $4, %rdi
    jl      .L_epilogue_loop_2

    vmovupd (%rcx), %ymm2             # Load 4 x elements
    vmovupd (%rsi), %ymm3             # Load 4 B elements
    vmulpd  %ymm2, %ymm3, %ymm3       # ymm3 = B * x
    vaddpd  %ymm3, %ymm1, %ymm1       # Accumulate sum_B

    addq    $32, %rcx
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .L_vec_loop_2

.L_epilogue_loop_2:
    testq   %rdi, %rdi
    jz      .L_combine_results

    vmovsd  (%rcx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1       # Accumulate into low lane of ymm1
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %rdi
    jmp     .L_epilogue_loop_2

.L_combine_results:
    # Reduce ymm1 (sum_B) to scalar in xmm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddsd  %xmm2, %xmm1, %xmm1       # xmm1 = sum_B

    # y_i = alpha * tmp_i + beta * sum_B
    # xmm7 = tmp_i, xmm1 = sum_B
    # ymm5 = alpha, ymm6 = beta (low 64 bits valid)
    vmulsd  %xmm5, %xmm7, %xmm0       # xmm0 = alpha * tmp_i
    vmulsd  %xmm6, %xmm1, %xmm1       # xmm1 = beta * sum_B
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 = y_i

    # Store y_i
    vmovsd  %xmm0, (%rbp)

    # Advance pointers
    addq    $8, %r15                # tmp++
    addq    $8, %rbp                # y++
    leaq    (%r14,%r12,8), %r14     # B += n * 8 (next row)

    decq    %r12
    jnz     .L_row_loop_2

.L_epilogue:
    # Restore stack and registers
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
