# atax function implementation
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# Memory:
#   A: m x n row-major, A[i*n + j]
#   x: n elements
#   y: n elements (output)
#   tmp: m elements (scratch)

    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp

    # Save key values in callee-saved registers
    movq    %rdi, %r12    # r12 = m
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = x
    movq    %r8, %rbx     # rbx = y
    movq    %r9, %r10     # r10 = tmp

    # Step 1: Zero out y[0..n-1]
    # y is in rbx, n is in r13

    # Use AVX to zero 4 doubles at a time
    vpxor   %ymm0, %ymm0, %ymm0   # zero ymm0
    movq    %r13, %rcx    # rcx = n
    andq    $~3, %rcx     # rcx = 4 * floor(n/4)
    movq    %rbx, %r11    # r11 = current pointer to y

    .Lzero_loop:
    testq   %rcx, %rcx
    je      .Lzero_done
    vmovupd %ymm0, (%r11)    # store 4 zeros (32 bytes)
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lzero_loop
    .Lzero_done:

    # Handle remainder: n & 3
    movq    %r13, %rcx
    andq    $3, %rcx        # rcx = n & 3 = remainder
    .Lzero_rem:
    testq   %rcx, %rcx
    je      .Lzero_rem_done
    # Use zero from ymm0
    vmovsd  %xmm0, (%r11)    # store zero double
    addq    $8, %r11
    subq    $1, %rcx
    jmp     .Lzero_rem
    .Lzero_rem_done:

    # Step 2: Main loop over rows i = 0 to m-1
    # r12 = m
    movq    $0, %rcx        # rcx = i (row index)
    .Lrow_loop:
    cmpq    %r12, %rcx
    jge     .Lrow_loop_end

    # For row i:
    # a. Compute tmp[i] = sum_j A[i][j] * x[j]
    #    A[i][j] is at A + i*n + j, x[j] is at x + j
    #    So A row pointer = A + i*n

    # Compute A row start: A + i * n
    movq    %rcx, %rax
    imulq   %r13, %rax      # rax = i * n
    leaq    (%r14, %rax, 1), %rax  # rax = A + i*n = pointer to A[i][0]

    # Now compute dot product: sum_{j=0}^{n-1} A[i][j] * x[j]
    # A[i][j] at rax + j*8, x[j] at r15 + j*8
    # Result stored in a register, then stored to tmp[i]

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0

    movq    %r13, %r11      # r11 = n (number of elements to process)
    andq    $~3, %r11       # r11 = 4 * floor(n/4)
    movq    %rax, %rdi      # rdi = A row pointer
    movq    %r15, %rsi      # rsi = x pointer

    .Ldot4:
    testq   %r11, %r11
    je      .Ldot4_done
    # Load 4 doubles from A row
    vmovupd (%rdi), %ymm2
    addq    $32, %rdi
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm3
    addq    $32, %rsi
    # Multiply: ymm2 * ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    # Add to accumulator
    vaddpd  %ymm2, %ymm0, %ymm0
    subq    $4, %r11
    jmp     .Ldot4
    .Ldot4_done:

    # Handle remainder
    movq    %r13, %r11
    andq    $3, %r11        # r11 = n & 3
    # rdi points to A[i][n - remainder], rsi points to x[n - remainder]
    .Ldot_rem:
    testq   %r11, %r11
    je      .Ldot_rem_done
    # Load one double from A row
    movsd   (%rdi), %xmm2
    addq    $8, %rdi
    # Load one double from x
    movsd   (%rsi), %xmm3
    addq    $8, %rsi
    # Multiply
    mulsd   %xmm3, %xmm2
    # Add to low element of ymm0
    addsd   %xmm2, %xmm0
    subq    $1, %r11
    jmp     .Ldot_rem
    .Ldot_rem_done:

    # Now ymm0 contains the dot product split across 4 doubles.
    # We need to sum all 4 elements of ymm0 into a single scalar.
    # Extract high 128 bits and add
    vextractf128 $1, %ymm0, %xmm1
    addpd   %xmm1, %xmm0
    # Now xmm0 has 2 doubles: [d0+d2, d1+d3]
    # Shuffle to add them
    movhlps %xmm0, %xmm1     # xmm1 = upper double of xmm0
    addsd   %xmm1, %xmm0     # xmm0 = total sum

    # Store to tmp[i]
    # tmp is in r10
    # tmp[i] = tmp + i*8
    movq    %rcx, %rax
    imulq   $8, %rax
    leaq    (%r10, %rax, 1), %rax
    movsd   %xmm0, (%rax)

    # b. For each column j: y[j] += A[i][j] * tmp[i]
    # tmp[i] is in xmm0 (scalar)
    # We need to iterate over j = 0 to n-1
    # A[i][j] is at A_row + j*8
    # y[j] is at y + j*8

    # Reload A row pointer
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r14, %rax, 1), %rax  # rax = A row pointer again

    # Process 4 at a time
    movq    %r13, %r11      # r11 = n
    andq    $~3, %r11       # r11 = 4 * floor(n/4)
    movq    %rax, %rdi      # rdi = A row pointer
    movq    %rbx, %rsi      # rsi = y pointer

    # Broadcast tmp[i] to ymm3
    # tmp[i] is stored at r10 + i*8, which we just computed
    # Reload it properly
    movq    %rcx, %rax
    imulq   $8, %rax
    leaq    (%r10, %rax, 1), %rax
    vbroadcastsd (%rax), %ymm3

    .Lscale4:
    testq   %r11, %r11
    je      .Lscale4_done
    # Load 4 doubles from A row
    vmovupd (%rdi), %ymm2
    addq    $32, %rdi
    # Multiply
    vmulpd  %ymm3, %ymm2, %ymm2
    # Load 4 doubles from y
    vmovupd (%rsi), %ymm1
    addq    $32, %rsi
    # Add
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store back to y
    subq    $32, %rsi
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %r11
    jmp     .Lscale4
    .Lscale4_done:

    # Handle remainder
    movq    %r13, %r11
    andq    $3, %r11
    # rdi points to A[i][n - remainder], rsi points to y[n - remainder]
    .Lscale_rem:
    testq   %r11, %r11
    je      .Lscale_rem_done
    # Load one double from A
    movsd   (%rdi), %xmm2
    addq    $8, %rdi
    # Multiply by tmp[i] - need to reload since xmm0 was used for sum
    # Actually we need to reload tmp[i]
    # tmp[i] is at r10 + i*8
    # But we can just use the broadcast from ymm3? No, that's vector.
    # Let's reload scalar
    movq    %rcx, %rax
    imulq   $8, %rax
    leaq    (%r10, %rax, 1), %rax
    movsd   (%rax), %xmm3
    # Now multiply
    mulsd   %xmm3, %xmm2
    # Load y[j]
    movsd   (%rsi), %xmm1
    addq    $8, %rsi
    # Add
    addsd   %xmm2, %xmm1
    # Store
    subq    $8, %rsi
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    subq    $1, %r11
    jmp     .Lscale_rem
    .Lscale_rem_done:

    # Next row
    addq    $1, %rcx
    jmp     .Lrow_loop
    .Lrow_loop_end:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
