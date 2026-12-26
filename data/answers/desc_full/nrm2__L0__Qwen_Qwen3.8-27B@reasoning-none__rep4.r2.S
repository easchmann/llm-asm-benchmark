    .file   "nrm2.S"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %rbx      # rbx = x

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0 (for odd tail)

    # Check if we have any elements
    testq   %r12, %r12
    jle     .Lsqrt

    # Handle unaligned prefix: process elements one at a time until
    # the current pointer is 16-byte aligned, or until n elements are processed.

    # r14 = index processed so far (starts at 0)
    movq    $0, %r14

.Lscalar_loop:
    # Check if we're done
    cmpq    %r14, %r12
    jge     .Lsqrt

    # Check if current pointer is 16-byte aligned
    leaq    (%rbx, %r14, 8), %rax   # rax = x + r14*8
    andq    $15, %rax
    je      .Laligned_loop          # if aligned, go to aligned loop

    # Process one scalar element
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r14
    jmp     .Lscalar_loop

.Laligned_loop:
    # Now x + r14*8 is 16-byte aligned.
    # Remaining elements = r12 - r14
    subq    %r14, %r12

    # If no remaining elements, go to sqrt
    testq   %r12, %r12
    jle     .Lsqrt

    # Set up pointer for aligned processing
    leaq    (%rbx, %r14, 8), %r15   # r15 = current aligned pointer

    # Number of 2-element chunks we can process
    movq    %r12, %r13
    shrq    $1, %r13                 # r13 = r12 / 2 (number of 16-byte chunks)

    # If no full chunks, go to tail
    testq   %r13, %r13
    jz      .Ltail

    # Initialize temporary accumulators for the vectorized part
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

.Lsse2_loop:
    # Load two doubles
    movsd   0(%r15), %xmm2
    movsd   8(%r15), %xmm3

    # Square them
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3

    # Add to accumulators
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm1

    addq    $16, %r15
    decq    %r13
    jne     .Lsse2_loop

    # If r12 was odd, there's one more element to process
    # r12 - 2*r13_original = parity
    # We used 2*r13 elements (r13 was the number of chunks)
    # Check if the original remaining count was odd
    # r12 - 2*(original r13) = r12 % 2
    # But we modified r13. Let's use the fact that:
    # original_r13 = ceil(r12/2) if odd, or r12/2 if even
    # Actually, simpler: if (r12 & 1) then one element left

    testq   $1, %r12
    jz      .Lsqrt

    # Process the remaining single element
    movsd   (%r15), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    jmp     .Lsqrt

.Ltail:
    # No full 16-byte chunks, so remaining elements are 1 (since r12 > 0 and r12/2 == 0)
    # Actually, if r12/2 == 0, then r12 is 1 (since r12 > 0)
    # Process that one element
    movsd   (%r15), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Lsqrt:
    # Take square root
    sqrtsd  %xmm0, %xmm0

    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   nrm2, .-nrm2
    .ident  "GCC: (GNU) 12.1.0"
    .section .note.GNU-stack,"",@progbits
