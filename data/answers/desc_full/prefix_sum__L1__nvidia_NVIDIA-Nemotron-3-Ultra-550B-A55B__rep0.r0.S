.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # %rdi = n, %rsi = a, %rdx = out

    # Zero running sum in %xmm2 (low 64 bits)
    vxorpd  %xmm2, %xmm2, %xmm2

    # Number of pairs = n / 2
    movq    %rdi, %rcx
    shrq    $1, %rcx
    testq   %rcx, %rcx
    je      .Lodd_check

.Lpair_loop:
    # Load two elements (16 bytes) from a
    vmovdqu (%rsi), %xmm0

    # Compute prefix sum within the pair:
    #   xmm1 = xmm0 shifted right by 8 bytes -> [0, a0]
    #   xmm0 = xmm0 + xmm1 -> [a0, a0+a1]
    vmovdqa %xmm0, %xmm1
    vpsrldq $8, %xmm1, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0

    # Add running sum (in %xmm2 low 64 bits) to both elements
    vmovdqa %xmm2, %xmm1
    vpunpcklqdq %xmm1, %xmm1, %xmm1   # duplicate running sum to both lanes
    vpaddq  %xmm1, %xmm0, %xmm0

    # Store the two results to out
    vmovdqu %xmm0, (%rdx)

    # Update running sum = high 64 bits of %xmm0 (which is running_sum + a0 + a1)
    vpsrldq $8, %xmm0, %xmm0
    vmovq   %xmm0, %xmm2

    # Advance pointers
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jne     .Lpair_loop

.Lodd_check:
    # If n is odd, process the last element
    testq   $1, %rdi
    je      .Ldone

    # Load last element (64 bits) into %xmm0 low 64 bits
    vmovq   (%rsi), %xmm0
    # Add running sum
    vpaddq  %xmm2, %xmm0, %xmm0
    # Store result
    vmovq   %xmm0, (%rdx)

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
