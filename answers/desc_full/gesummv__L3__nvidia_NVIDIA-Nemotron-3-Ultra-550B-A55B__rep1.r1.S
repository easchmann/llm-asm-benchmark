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

    # Allocate 32 bytes on stack (16-byte aligned) for alpha, beta, and saved XMM6
    subq    $32, %rsp

    # Save alpha, beta (passed in XMM0, XMM1) and callee-saved XMM6
    vmovsd  %xmm0, (%rsp)           # alpha
    vmovsd  %xmm1, 8(%rsp)          # beta
    vmovsd  %xmm6, 16(%rsp)         # save XMM6

    # Save integer arguments to callee-saved registers
    movq    %rdi, %rbx              # RBX = n
    movq    %rsi, %r12              # R12 = A (base)
    movq    %rdx, %r13              # R13 = B (base)
    movq    %rcx, %r14              # R14 = tmp (base, unused)
    movq    %r8,  %r15              # R15 = x (base)
    movq    %r9,  %rbp              # RBP = y (output pointer)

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

    # Zero scalar remainder accumulators (XMM4 for A, XMM5 for B)
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5

    # Vectorized loop: process 4 doubles per iteration (AVX2 256-bit)
    movq    %rbx, %rcx
    shrq    $2, %rcx                # RCX = n / 4
    testq   %rcx, %rcx
    jz      .remainder

.vec_loop:
    vmovupd (%r8),  %ymm2           # Load 4 elements of x
    vmovupd (%rsi), %ymm3           # Load 4 elements of A row
    vmulpd  %ymm2, %ymm3, %ymm3     # A * x
    vaddpd  %ymm3, %ymm0, %ymm0     # Accumulate A*x

    vmovupd (%rdi), %ymm3           # Load 4 elements of B row
    vmulpd  %ymm2, %ymm3, %ymm3     # B * x
    vaddpd  %ymm3, %ymm1, %ymm1     # Accumulate B*x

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
    vmovsd  (%r8),  %xmm0           # Load x[i]
    vmovsd  (%rsi), %xmm2           # Load A[row, i]
    vmovsd  (%rdi), %xmm3           # Load B[row, i]

    vmulsd  %xmm0, %xmm2, %xmm2     # A * x
    vaddsd  %xmm2, %xmm4, %xmm4     # Accumulate A*x remainder

    vmulsd  %xmm0, %xmm3, %xmm3     # B * x
    vaddsd  %xmm3, %xmm5, %xmm5     # Accumulate B*x remainder

    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .rem_loop

.hsum:
    # Reload alpha and beta from stack
    vmovsd  (%rsp), %xmm2           # alpha
    vmovsd  8(%rsp), %xmm3          # beta

    # Horizontal sum of YMM0 (A*x) -> XMM0
    vextractf128 $1, %ymm0, %xmm6   # Extract high 128 bits
    vaddpd       %xmm6, %xmm0, %xmm0# Add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0# Horizontal add -> sum in low 64 bits
    vaddsd       %xmm4, %xmm0, %xmm0# Add scalar remainder

    # Horizontal sum of YMM1 (B*x) -> XMM1
    vextractf128 $1, %ymm1, %xmm6
    vaddpd       %xmm6, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm5, %xmm1, %xmm1

    # Scale and combine: y[i] = alpha * sum_a + beta * sum_b
    vmulsd  %xmm2, %xmm0, %xmm0     # alpha * sum_a
    vmulsd  %xmm3, %xmm1, %xmm1     # beta * sum_b
    vaddsd  %xmm1, %xmm0, %xmm0     # y[i]

    # Store result
    vmovsd  %xmm0, (%rbp)

    # Advance to next row
    addq    $8, %rbp                # y pointer
    incq    %rax                    # i++
    jmp     .outer_loop

.done:
    # Restore XMM6
    vmovsd  16(%rsp), %xmm6

    # Epilogue: restore stack and registers
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %rax
    ret

.size gesummv, .-gesummv
