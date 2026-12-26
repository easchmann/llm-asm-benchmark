.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved integer registers (RBX, R12-R15)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx              # RBX = n
    movq    %rsi, %r12              # R12 = A (base)
    movq    %rdx, %r13              # R13 = B (base)
    movq    %r8,  %r14              # R14 = x (base)
    movq    %r9,  %r15              # R15 = y (output pointer)

    # Save alpha/beta to caller-saved XMM registers
    vmovapd %xmm0, %xmm4            # XMM4 = alpha
    vmovapd %xmm1, %xmm5            # XMM5 = beta

    # Initialize row pointers
    movq    %r12, %rsi              # RSI = current row of A
    movq    %r13, %rdi              # RDI = current row of B
    xorq    %rax, %rax              # RAX = row index i = 0

.outer_loop:
    cmpq    %rbx, %rax              # Compare i with n
    jge     .done                   # If i >= n, exit

    # Reset x pointer for this row
    movq    %r14, %r8               # R8 = current pointer into x

    # Zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # Vector accumulator for A*x
    vxorpd  %ymm3, %ymm3, %ymm3     # Vector accumulator for B*x
    vxorpd  %xmm0, %xmm0, %xmm0     # Scalar accumulator for A*x
    vxorpd  %xmm1, %xmm1, %xmm1     # Scalar accumulator for B*x

    # Vectorized loop: process 4 doubles per iteration (AVX2 256-bit)
    movq    %rbx, %rcx
    shrq    $2, %rcx                # RCX = n / 4
    testq   %rcx, %rcx
    jz      .remainder

.vec_loop:
    vmovupd (%r8),  %ymm0           # Load 4 elements of x
    vmovupd (%rsi), %ymm1           # Load 4 elements of A row
    vmulpd  %ymm0, %ymm1, %ymm1     # A * x
    vaddpd  %ymm1, %ymm2, %ymm2     # Accumulate A*x

    vmovupd (%rdi), %ymm1           # Load 4 elements of B row
    vmulpd  %ymm0, %ymm1, %ymm1     # B * x
    vaddpd  %ymm1, %ymm3, %ymm3     # Accumulate B*x

    addq    $32, %r8                # Advance x pointer (4 * 8)
    addq    $32, %rsi               # Advance A row pointer
    addq    $32, %rdi               # Advance B row pointer

    decq    %rcx
    jnz     .vec_loop

.remainder:
    # Scalar cleanup for remaining 0-3 elements
    movq    %rbx, %rcx
    andq    $3, %rcx                # RCX = n % 4
    jz      .hsum

.rem_loop:
    vmovsd  (%r8),  %xmm6           # Load x[i]
    vmovsd  (%rsi), %xmm7           # Load A[row, i]
    vmulsd  %xmm6, %xmm7, %xmm7     # A * x
    vaddsd  %xmm7, %xmm0, %xmm0     # Accumulate A*x remainder

    vmovsd  (%rdi), %xmm7           # Load B[row, i]
    vmulsd  %xmm6, %xmm7, %xmm7     # B * x
    vaddsd  %xmm7, %xmm1, %xmm1     # Accumulate B*x remainder

    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .rem_loop

.hsum:
    # Horizontal sum of YMM2 (A*x) -> XMM2
    vextractf128 $1, %ymm2, %xmm7   # Extract high 128 bits to XMM7
    vaddpd       %xmm7, %xmm2, %xmm2# Add high to low
    vhaddpd      %xmm2, %xmm2, %xmm2# Horizontal add -> sum in low 64 bits
    vaddsd       %xmm0, %xmm2, %xmm2# Add scalar remainder

    # Horizontal sum of YMM3 (B*x) -> XMM3
    vextractf128 $1, %ymm3, %xmm7
    vaddpd       %xmm7, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vaddsd       %xmm1, %xmm3, %xmm3

    # Scale and combine: y[i] = alpha * sum_a + beta * sum_b
    vmulsd  %xmm4, %xmm2, %xmm2     # alpha * sum_a
    vmulsd  %xmm5, %xmm3, %xmm3     # beta * sum_b
    vaddsd  %xmm3, %xmm2, %xmm2     # y[i]

    # Store result
    vmovsd  %xmm2, (%r15)

    # Advance to next row
    addq    $8, %r15                # y pointer
    incq    %rax                    # i++
    jmp     .outer_loop

.done:
    # Restore callee-saved integer registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
