.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved register r12
    pushq   %r12

    # Register allocation:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
    # We'll use:
    # r10 = n
    # r11 = row stride in bytes (n * 8)
    # r12 = vector_limit (largest multiple of 4 <= n)
    # rax = outer loop index i
    # rsi = current row of A (updated each outer iteration)
    # rdx = current row of B (updated each outer iteration)
    # r8  = base of x (constant)
    # r9  = current output pointer in y (updated each outer iteration)
    # rcx = inner element index (0, 4, 8, ... then scalar)
    # xmm0, xmm1 = alpha, beta (preserved)
    # ymm2, ymm3 = vector accumulators for A*x and B*x
    # ymm4, ymm5, ymm6 = temporaries for loads and multiply
    # xmm7, xmm8 = scalar accumulators for remainder

    movq    %rdi, %r10          # r10 = n

    # Compute row stride = n * 8
    movq    %r10, %r11
    shlq    $3, %r11            # r11 = n * 8

    # Compute vector_limit = n & ~3 (largest multiple of 4 <= n)
    movq    %r10, %r12
    andq    $-4, %r12           # r12 = n rounded down to multiple of 4

    # Outer loop index i = 0
    xorq    %rax, %rax

.outer_loop:
    # Zero vector accumulators
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = 0 (A*x)
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = 0 (B*x)
    # Zero scalar remainder accumulators
    vxorpd  %xmm7, %xmm7, %xmm7   # xmm7 = 0
    vxorpd  %xmm8, %xmm8, %xmm8   # xmm8 = 0

    # Inner element index = 0
    xorq    %rcx, %rcx

    # Vector loop: process 4 doubles per iteration while rcx < vector_limit
    cmpq    %r12, %rcx
    jge     .scalar_loop

.vector_loop:
    # Load 4 doubles from current row of A, B, and vector x
    vmovupd (%rsi,%rcx,8), %ymm5      # A[i*n + rcx ... rcx+3]
    vmovupd (%rdx,%rcx,8), %ymm6      # B[i*n + rcx ... rcx+3]
    vmovupd (%r8,%rcx,8),  %ymm4      # x[rcx ... rcx+3]

    # Multiply A_chunk * x_chunk and B_chunk * x_chunk
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6

    # Accumulate
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm3, %ymm3

    # Increment element index by 4
    addq    $4, %rcx
    cmpq    %r12, %rcx
    jl      .vector_loop

.scalar_loop:
    # Process remaining 0-3 elements
    cmpq    %r10, %rcx
    jge     .reduce

    movsd   (%rsi,%rcx,8), %xmm5      # A[i*n + rcx]
    movsd   (%rdx,%rcx,8), %xmm6      # B[i*n + rcx]
    movsd   (%r8,%rcx,8),  %xmm4      # x[rcx]

    mulsd   %xmm4, %xmm5
    mulsd   %xmm4, %xmm6

    addsd   %xmm5, %xmm7              # accumulate A remainder
    addsd   %xmm6, %xmm8              # accumulate B remainder

    incq    %rcx
    jmp     .scalar_loop

.reduce:
    # Horizontal reduction of ymm2 (4 doubles) -> xmm2 (scalar)
    vextractf128 $1, %ymm2, %xmm4     # high 128 bits of ymm2
    vaddpd  %xmm4, %xmm2, %xmm2       # add high to low (now 2 partial sums)
    vpermilpd $1, %xmm2, %xmm4        # swap the two doubles
    vaddsd  %xmm4, %xmm2, %xmm2       # final sum in low double of xmm2

    # Horizontal reduction of ymm3 -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Add scalar remainders
    addsd   %xmm7, %xmm2
    addsd   %xmm8, %xmm3

    # Scale by alpha and beta
    mulsd   %xmm0, %xmm2              # alpha * (A*x)
    mulsd   %xmm1, %xmm3              # beta * (B*x)

    # Sum and store to y[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9)

    # Advance to next row
    addq    %r11, %rsi                # A_row += row_stride
    addq    %r11, %rdx                # B_row += row_stride
    addq    $8, %r9                   # y_ptr += 8

    # Next outer iteration
    incq    %rax
    cmpq    %r10, %rax
    jl      .outer_loop

    # Epilogue
    popq    %r12
    ret

.size gesummv, .-gesummv
