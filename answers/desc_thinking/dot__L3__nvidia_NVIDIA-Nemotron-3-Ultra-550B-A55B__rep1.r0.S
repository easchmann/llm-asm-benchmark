.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Return: xmm0 = sum (double)

    vxorpd   %ymm0, %ymm0, %ymm0          # Zero accumulator (ymm0)
    vxorpd   %ymm1, %ymm1, %ymm1          # Zero temporary

    cmpq     $3, %rdi
    jle      .L_scalar_entry              # If n <= 3, skip vector loop

    # Vector loop: process 4 doubles per iteration (AVX2, 256-bit)
.L_vector_loop:
    vmovupd  (%rsi), %ymm1                # Load 4 elements from x
    vmulpd   (%rdx), %ymm1, %ymm1         # Multiply by 4 elements from y
    vaddpd   %ymm1, %ymm0, %ymm0          # Accumulate

    addq     $32, %rsi                    # Advance x by 4*8 bytes
    addq     $32, %rdx                    # Advance y by 4*8 bytes
    subq     $4, %rdi                     # Decrement n by 4
    cmpq     $3, %rdi
    jg       .L_vector_loop               # Continue while n > 3 (i.e. >= 4)

    # Horizontal reduction of ymm0 (4 doubles -> 1 double)
    vextractf128 $1, %ymm0, %xmm1         # Extract high 128 bits to xmm1
    vaddpd   %xmm1, %xmm0, %xmm0          # Add high and low halves
    vhaddpd  %xmm0, %xmm0, %xmm0          # Horizontal add pairs
    vhaddpd  %xmm0, %xmm0, %xmm0          # Horizontal add again -> result in low 64 bits of xmm0

    testq    %rdi, %rdi
    je       .L_done                      # If remainder is 0, finish

    # Scalar cleanup for remaining 1, 2, or 3 elements
.L_scalar_entry:
.L_scalar_loop:
    movsd    (%rsi), %xmm1                # Load x[i]
    mulsd    (%rdx), %xmm1                # Multiply by y[i]
    addsd    %xmm1, %xmm0                 # Accumulate to result (low 64 bits of xmm0)

    decq     %rdi
    je       .L_done
    addq     $8, %rsi
    addq     $8, %rdx
    jmp      .L_scalar_loop

.L_done:
    vzeroupper                            # Clear upper YMM state for ABI compliance
    ret

.size dot, .-dot
