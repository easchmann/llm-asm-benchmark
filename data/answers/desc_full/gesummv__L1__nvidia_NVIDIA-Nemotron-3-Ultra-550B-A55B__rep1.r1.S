.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double*)
    # rdx = B (const double*)
    # rcx = tmp (double*)
    # r8  = x (const double*)
    # r9  = y (double*)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm2          # ymm2 = alpha
    vbroadcastsd  %xmm1, %ymm3          # ymm3 = beta

    # Set up loop invariants
    movq    %rdi, %r10                  # r10 = n
    movq    %rdi, %r11
    shlq    $3, %r11                    # r11 = n * 8 (row stride in bytes)

    movq    %rsi, %r12                  # r12 = base of A
    movq    %rdx, %r13                  # r13 = base of B
    movq    %rcx, %r14                  # r14 = tmp
    movq    %r9,  %r15                  # r15 = y
    # r8 = x (base pointer, constant)

    xorq    %rbx, %rbx                  # rbx = row index i = 0

.Louter_loop:
    # Initialize vector accumulators for dot products
    vxorpd  %ymm0, %ymm0, %ymm0         # sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1         # sumB = 0

    # Inner loop over columns (step 4)
    movq    %r10, %rcx                  # rcx = n (columns remaining)
    movq    %r12, %rsi                  # rsi = pointer into A row
    movq    %r13, %rdi                  # rdi = pointer into B row
    movq    %r8,  %r9                   # r9  = pointer into x

.Linner_loop:
    cmpq    $4, %rcx
    jl      .Lremainder

    # Load 4 doubles from A, B, x
    vmovupd (%rsi), %ymm4               # A[i][j..j+3]
    vmovupd (%rdi), %ymm5               # B[i][j..j+3]
    vmovupd (%r9),  %ymm6               # x[j..j+3]

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm4, %ymm4         # A * x
    vmulpd  %ymm6, %ymm5, %ymm5         # B * x
    vaddpd  %ymm4, %ymm0, %ymm0         # sumA += A*x
    vaddpd  %ymm5, %ymm1, %ymm1         # sumB += B*x

    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Linner_loop

.Lremainder:
    # Handle remaining 1,2,3 elements with scalar operations
    testq   %rcx, %rcx
    jz      .Lhorizontal_sum

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdi), %xmm5
    vmovsd  (%r9),  %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm0, %xmm0         # accumulate into low lane of ymm0
    vaddsd  %xmm5, %xmm1, %xmm1         # accumulate into low lane of ymm1

    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_loop

.Lhorizontal_sum:
    # Horizontal sum of the 4 lanes in ymm0 (sumA)
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0

    # Horizontal sum of the 4 lanes in ymm1 (sumB)
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1

    # Now low 64 bits of xmm0 hold sumA, xmm1 hold sumB
    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%r14)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm2, %xmm0, %xmm0         # xmm2 low = alpha
    vmulsd  %xmm3, %xmm1, %xmm1         # xmm3 low = beta
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)

    # Advance to next row
    addq    %r11, %r12                  # A_row += stride
    addq    %r11, %r13                  # B_row += stride
    addq    $8, %r14                    # tmp++
    addq    $8, %r15                    # y++

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Louter_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
