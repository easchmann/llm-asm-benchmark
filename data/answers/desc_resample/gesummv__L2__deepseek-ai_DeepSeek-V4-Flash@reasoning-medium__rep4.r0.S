.globl gesummv
.text
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments we need later in callee-saved registers
    movq    %rdi, %r13              # r13 = n
    vmovapd %xmm0, %xmm10           # xmm10 = alpha
    vmovapd %xmm1, %xmm11           # xmm11 = beta
    movq    %rsi, %r14              # r14 = A (current row pointer)
    movq    %rdx, %r15              # r15 = B (current row pointer)
    movq    %rcx, %rbx              # rbx = tmp pointer
    movq    %r8,  %r12              # r12 = x (constant)
    movq    %r9,  %rbp              # rbp = y pointer

    # Compute row stride = n * 8 (bytes per row)
    movq    %r13, %rdx
    shlq    $3, %rdx                # rdx = row_stride

    # i = 0
    xorq    %r11, %r11

.Lloop_i:
    cmpq    %r13, %r11
    jge     .Ldone

    # Zero accumulators for this row
    vxorpd  %ymm12, %ymm12, %ymm12  # sumA vector
    vxorpd  %ymm13, %ymm13, %ymm13  # sumB vector

    # j = 0
    xorq    %r9, %r9

.Linner_vector:
    # Check if remaining elements >= 4
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .Ltail

    # Process 4 elements at a time
    vmovupd (%r14, %r9, 8), %ymm0   # A[i, j:j+3]
    vmovupd (%r12, %r9, 8), %ymm1   # x[j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm0     # A * x
    vaddpd  %ymm0, %ymm12, %ymm12   # accumulate

    vmovupd (%r15, %r9, 8), %ymm0   # B[i, j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm2     # B * x (reuse x loaded in ymm1)
    vaddpd  %ymm2, %ymm13, %ymm13   # accumulate

    addq    $4, %r9
    jmp     .Linner_vector

.Ltail:
    # Scalar tail for remaining 0..3 elements
.Ltail_loop:
    cmpq    %r13, %r9
    jge     .Lrow_done

    vmovsd  (%r14, %r9, 8), %xmm0   # A[i, j]
    vmovsd  (%r12, %r9, 8), %xmm1   # x[j]
    vmovsd  (%r15, %r9, 8), %xmm2   # B[i, j]

    vmulsd  %xmm0, %xmm1, %xmm0     # A*x
    vaddsd  %xmm0, %xmm4, %xmm4     # sumA += A*x

    vmulsd  %xmm2, %xmm1, %xmm2     # B*x
    vaddsd  %xmm2, %xmm5, %xmm5     # sumB += B*x

    incq    %r9
    jmp     .Ltail_loop

.Lrow_done:
    # Reduce vector accumulators to scalar sums
    # ymm12 -> xmm4 (sumA)
    vextractf128 $1, %ymm12, %xmm0
    vaddpd  %xmm12, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm4

    # ymm13 -> xmm5 (sumB)
    vextractf128 $1, %ymm13, %xmm1
    vaddpd  %xmm13, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm5

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm10, %xmm4, %xmm0    # alpha * sumA
    vmulsd  %xmm11, %xmm5, %xmm1    # beta * sumB
    vaddsd  %xmm0, %xmm1, %xmm0     # y[i]
    vmovsd  %xmm0, (%rbp)           # store y[i]

    # Store tmp[i] = sumA (optional)
    vmovsd  %xmm4, (%rbx)

    # Advance pointers to next row
    addq    %rdx, %r14              # A += row_stride
    addq    %rdx, %r15              # B += row_stride
    addq    %rdx, %rbx              # tmp += row_stride
    addq    %rdx, %rbp              # y += row_stride

    incq    %r11                    # i++
    jmp     .Lloop_i

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
