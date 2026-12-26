.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers and align stack to 16 bytes
    pushq   %rax                    # Scratch register for stack alignment (7 pushes total = 56 bytes)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx              # RBX = n
    movq    %rsi, %r12              # R12 = A (base)
    movq    %rdx, %r13              # R13 = B (base)
    movq    %rcx, %r14              # R14 = tmp (base, unused)
    movq    %r8,  %r15              # R15 = x (base)
    movq    %r9,  %rbp              # RBP = y (output pointer)

    # Save alpha, beta (passed in XMM0, XMM1)
    vmovsd  %xmm0, %xmm5            # XMM5 = alpha
    vmovsd  %xmm1, %xmm6            # XMM6 = beta

    # Initialize row pointers for A and B
    movq    %r12, %rsi              # RSI = current row of A
    movq    %r13, %rdi              # RDI = current row of B
    xorq    %rax, %rax              # RAX = row index i = 0

.outer_loop:
    cmpq    %rbx, %rax              # Compare i with n
    jge     .done                   # If i >= n, exit

    # Reset x pointer for this row
    movq    %r15, %r8               # R8 = current pointer into x

    # Zero vector accumulators (YMM0 for A*x, YMM1 for B*x)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # Vectorized loop: process 4 doubles per iteration (AVX2 256-bit)
    movq    %rbx, %rcx
    shrq    $2, %rcx                # RCX = n / 4
    testq   %rcx, %rcx
    jz      .remainder

.vec_loop:
    vmovupd (%r8),  %ymm2           # Load 4 elements of x
    vmovupd (%rsi), %ymm3           # Load 4 elements of A row
    vmovupd (%rdi), %ymm4           # Load 4 elements of B row

    vmulpd  %ymm2, %ymm3, %ymm3     # A * x
    vaddpd  %ymm3, %ymm0, %ymm0     # Accumulate A*x

    vmulpd  %ymm2, %ymm4, %ymm4     # B * x
    vaddpd  %ymm4, %ymm1, %ymm1     # Accumulate B*x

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
    vmovsd  (%r8),  %xmm2           # Load x[i]
    vmovsd  (%rsi), %xmm3           # Load A[row, i]
    vmovsd  (%rdi), %xmm4           # Load B[row, i]

    vmulsd  %xmm2, %xmm3, %xmm3     # A * x
    vaddsd  %xmm3, %xmm0, %xmm0     # Accumulate A*x (low 64 bits of YMM0)

    vmulsd  %xmm2, %xmm4, %xmm4     # B * x
    vaddsd  %xmm4, %xmm1, %xmm1     # Accumulate B*x (low 64 bits of YMM1)

    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .rem_loop

.hsum:
    # Horizontal sum of YMM0 (A*x) -> XMM0
    vextractf128 $1, %ymm0, %xmm2   # Extract high 128 bits
    vaddpd       %xmm2, %xmm0, %xmm0# Add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0# Horizontal add -> sum in low 64 bits

    # Horizontal sum of YMM1 (B*x) -> XMM1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1

    # Scale and combine: y[i] = alpha * sum_a + beta * sum_b
    vmulsd  %xmm5, %xmm0, %xmm0     # alpha * sum_a
    vmulsd  %xmm6, %xmm1, %xmm1     # beta * sum_b
    vaddsd  %xmm1, %xmm0, %xmm0     # y[i]

    # Store result
    vmovsd  %xmm0, (%rbp)

    # Advance to next row
    addq    $8, %rbp                # y pointer
    incq    %rax                    # i++
    jmp     .outer_loop

.done:
    # Epilogue: restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %rax
    ret

.size gesummv, .-gesummv
