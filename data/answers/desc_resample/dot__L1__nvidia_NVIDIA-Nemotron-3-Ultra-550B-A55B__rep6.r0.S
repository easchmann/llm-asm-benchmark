.section .text
.globl dot
.type dot, @function
.cfi_startproc
dot:
    # Arguments:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # %rdx = y (const double *)
    # Return: %xmm0 (double)

    movq    %rdi, %rcx            # Copy n to counter register
    vxorpd  %ymm0, %ymm0, %ymm0   # Zero vector accumulator (4 doubles)
    cmpq    $4, %rcx
    jl      .L_scalar_loop        # If n < 4, skip vector loop

.L_vector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y (unaligned)
    vmulpd  %ymm2, %ymm1, %ymm1   # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # Accumulate sum
    addq    $32, %rsi             # Advance x pointer (4 * 8 bytes)
    addq    $32, %rdx             # Advance y pointer
    subq    $4, %rcx              # Decrement counter by 4
    cmpq    $4, %rcx
    jge     .L_vector_loop        # Continue while counter >= 4

.L_scalar_loop:
    testq   %rcx, %rcx
    jz      .L_hsum               # If no remainder, jump to horizontal sum
    vxorpd  %xmm1, %xmm1, %xmm1   # Zero scalar accumulator

.L_scalar_iter:
    movsd   (%rsi), %xmm2         # Load x[i]
    mulsd   (%rdx), %xmm2         # Multiply by y[i]
    addsd   %xmm2, %xmm1          # Accumulate scalar sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_iter

    # Add scalar remainder to vector accumulator (low 64 bits of ymm0)
    vaddsd  %xmm1, %xmm0, %xmm0

.L_hsum:
    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits (2 doubles) to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # Add high and low halves -> xmm0 has 2 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0       # Horizontal add -> low 64 bits contains total sum
    ret
.cfi_endproc
.size dot, .-dot
