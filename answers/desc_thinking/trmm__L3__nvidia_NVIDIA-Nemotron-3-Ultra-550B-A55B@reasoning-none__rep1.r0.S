.section .text
.global trmm
.type trmm, @function
trmm:
    # Function prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments from registers (System V AMD64 ABI)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq %rdi, %rbp         # m
    movq %rsi, %r12         # n
    vmovsd %xmm0, %xmm10    # alpha (scalar double)
    movq %rdx, %r13         # A
    movq %rcx, %r14         # B

    # Early exit if n == 0 or m == 0 (though problem states m,n >= 1)
    testq %r12, %r12
    jz .Lend
    testq %rbp, %rbp
    jz .Lend

    # Broadcast alpha to ymm10 (4 doubles)
    vbroadcastsd %xmm10, %ymm10

    # Precompute stride_A = m * 8, stride_B = n * 8
    leaq (%rbp,%rbp,8), %rdi    # rdi = m * 9 (temp)
    salq $3, %rdi               # rdi = m * 8 * 9? No.
    # Correct: stride_A = m * sizeof(double) = m * 8
    movq %rbp, %rdi
    salq $3, %rdi               # rdi = m * 8 (stride_A)
    movq %rdi, %r15             # r15 = stride_A

    movq %r12, %rdi
    salq $3, %rdi               # rdi = n * 8 (stride_B)
    movq %rdi, %r8              # r8 = stride_B

    # Outer loop over rows i of B (0 to m-1)
    # r9 = i (row index)
    xorq %r9, %r9
.Louter_loop:
    # Load B[i, :] into YMM registers (4 YMM regs = 32 doubles = 4 cache lines)
    # We use ymm0, ymm1, ymm2, ymm3 for the 4 accumulators (result for row i)
    # Initialize accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Inner loop over k (i to m-1)
    # r10 = k (column index of A / row index of B for k > i)
    # Base pointer for B[k, :] = B + k * stride_B
    movq %r9, %r10
.Linner_loop:
    # Compute address of A[k, i] (since we need A^T[i, k] = A[k, i])
    # A is row-major: A + k * stride_A + i * 8
    leaq (%r13, %r10, 8), %rdi      # rdi = A + k*8
    addq %r15, %rdi                 # rdi += k*stride_A? No.
    # Correct: A[k, i] is at A + k * stride_A + i * 8
    # r15 = stride_A = m*8
    # r9 = i
    leaq (%r13, %r10, 8), %rdi      # A + k*8 (wrong)
    # Let's do: rdi = A + k * stride_A + i * 8
    movq %r10, %rdi
    imulq %r15, %rdi                # rdi = k * stride_A
    addq %r13, %rdi                 # rdi = A + k * stride_A
    addq %r9, %rdi                  # rdi += i (index)
    addq %r9, %rdi                  # rdi += i*8? No, r9 is index, need *8.
    # r9 is i. Offset = i*8.
    leaq (%rdi, %r9, 8), %rdi       # rdi = A + k*stride_A + i*8

    # Load a_ki = A[k, i] (scalar double)
    vmovsd (%rdi), %xmm4

    # Broadcast a_ki to ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k, :] (4 ymm registers)
    # B[k, :] starts at B + k * stride_B
    leaq (%r14, %r10, 8), %rsi      # rsi = B + k*8 (wrong)
    movq %r10, %rsi
    imulq %r8, %rsi                 # rsi = k * stride_B
    addq %r14, %rsi                 # rsi = B + k * stride_B

    # Load 4 ymm vectors (32 doubles) from B[k, :]
    vmovupd (%rsi), %ymm5
    vmovupd 32(%rsi), %ymm6
    vmovupd 64(%rsi), %ymm7
    vmovupd 96(%rsi), %ymm8

    # FMACC: acc += a_ki * B[k, :]
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3

    # Increment k
    incq %r10
    cmpq %rbp, %r10
    jl .Linner_loop

    # After inner loop, multiply accumulators by alpha
    vmulpd %ymm10, %ymm0, %ymm0
    vmulpd %ymm10, %ymm1, %ymm1
    vmulpd %ymm10, %ymm2, %ymm2
    vmulpd %ymm10, %ymm3, %ymm3

    # Store result to B[i, :]
    # B[i, :] starts at B + i * stride_B
    movq %r9, %rdi
    imulq %r8, %rdi                 # rdi = i * stride_B
    addq %r14, %rdi                 # rdi = B + i * stride_B

    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)

    # Next row i
    incq %r9
    cmpq %rbp, %r9
    jl .Louter_loop

.Lend:
    # Epilogue: restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size trmm, .-trmm
