	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # Arguments: %rdi = n, %rsi = x (double pointer)
    # Return value in %xmm0 (sqrt result)

    # Check if n == 0 (edge case)
    testq   %rdi, %rdi
    je      .Ldone

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0

    # Loop over elements, scalar approach
    # %rdi = n (count)
    # %rsi = x (base pointer)

.Lloop:
    # Load x[i]
    # We need to track index or use pointer increment
    # Let's use %rax as index * 8 (byte offset)
    # Actually, simpler: increment pointer each time

    # Let's use a different approach:
    # %rcx = remaining count
    # %rdx = current pointer

    # Reinitialize for cleaner loop
    movq    %rdi, %rcx        # rcx = n
    movq    %rsi, %rdx        # rdx = x

.Lloop2:
    movsd   (%rdx), %xmm1     # load x[i]
    addq    $8, %rdx          # x += 8 (next double)
    mulsd   %xmm1, %xmm1      # xmm1 = x[i] * x[i]
    addsd   %xmm1, %xmm0      # xmm0 += x[i]*x[i]
    decq    %rcx
    jnz     .Lloop2

    # Compute square root
    sqrtsd  %xmm0, %xmm0

.Ldone:
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
