.section .rodata
.align 32
LC0:
    .double 0.33333333333333331483   # 1/3 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Prologue: save callee-saved registers and maintain 16-byte stack alignment
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument assignment per System V AMD64 ABI:
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %rbx          # RBX = tsteps
    movq    %rsi, %r12          # R12 = n (original n)
    movq    %rdx, %r13          # R13 = current input array (A)
    movq    %rcx, %r14          # R14 = current output array (B)

    # Half-step counter = 2 * tsteps
    shlq    $1, %rbx            # RBX = 2 * tsteps

    # Compute interior_size = n - 2
    movq    %r12, %rax
    subq    $2, %rax            # RAX = n - 2

    # Divide interior_size by 4 to get num_vectors and remainder
    movq    $4, %rcx
    xorq    %rdx, %rdx
    divq    %rcx                # RAX = quotient (num_vectors), RDX = remainder
    movq    %rax, %r15          # R15 = num_vectors
    movq    %rdx, %r10          # R10 = remainder (0..3)

    # Broadcast 1/3 into YMM0
    vbroadcastsd  LC0(%rip), %ymm0

half_step_loop:
    # Vector loop: process 4 elements per iteration
    movq    %r15, %rcx          # RCX = num_vectors
    xorq    %rax, %rax          # RAX = byte offset (starts at 0)
    testq   %rcx, %rcx
    jz      vector_loop_done

vector_loop:
    # Load three overlapping vectors from input array
    vmovupd (%r13,%rax), %ymm1          # input[i-1 .. i+2]
    vmovupd 8(%r13,%rax), %ymm2         # input[i .. i+3]
    vmovupd 16(%r13,%rax), %ymm3        # input[i+1 .. i+4]

    # Sum them
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm4, %ymm4

    # Store to output at position i (offset + 8 bytes = +1 element)
    vmovupd %ymm4, 8(%r14,%rax)

    # Advance by 4 doubles = 32 bytes
    addq    $32, %rax
    decq    %rcx
    jnz     vector_loop

vector_loop_done:
    # Scalar loop for remainder elements (1 to 3)
    movq    %r10, %rcx          # RCX = remainder
    testq   %rcx, %rcx
    jz      scalar_loop_done

    # RAX currently = 32 * num_vectors (byte offset for the first remainder element's predecessor)
    # Input pointer for first remainder element (index = 1 + 4*num_vectors):
    leaq    8(%r13,%rax), %rsi  # RSI = &input[1 + 4*num_vectors]
    # Output pointer for first remainder element:
    leaq    8(%r14,%rax), %rdi  # RDI = &output[1 + 4*num_vectors]

scalar_loop:
    # Load input[i-1], input[i], input[i+1]
    vmovsd  -8(%rsi), %xmm1     # input[i-1]
    vmovsd  (%rsi), %xmm2       # input[i]
    vmovsd  8(%rsi), %xmm3      # input[i+1]

    # Sum
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    # Multiply by 1/3 (lower 64 bits of YMM0)
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store to output[i]
    vmovsd  %xmm1, (%rdi)

    # Advance pointers by one double (8 bytes)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     scalar_loop

scalar_loop_done:
    # Swap input and output pointers for next half-step
    movq    %r13, %rsi
    movq    %r14, %r13
    movq    %rsi, %r14

    # Decrement half-step counter and loop
    decq    %rbx
    jnz     half_step_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
