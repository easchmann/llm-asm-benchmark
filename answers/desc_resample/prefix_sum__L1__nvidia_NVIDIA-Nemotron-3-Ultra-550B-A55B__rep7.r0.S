.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (long)
    # rsi = a (const long*)
    # rdx = out (long*)
    # n >= 1

    # Initialize running sum to 0 (broadcasted in xmm1)
    vxorps  %xmm1, %xmm1, %xmm1

    # Number of pairs = n / 2
    mov     %rdi, %rcx
    shr     $1, %rcx

    test    %rcx, %rcx
    jz      .Lodd_check

.Lpair_loop:
    # Load two elements (16 bytes)
    vmovdqu (%rsi), %xmm0

    # Inclusive scan of the pair: [a0, a1] -> [a0, a0+a1]
    vpsrldq $8, %xmm0, %xmm2        # xmm2 = [0, a0]
    vpaddq  %xmm2, %xmm0, %xmm0     # xmm0 = [a0, a0+a1]

    # Add running sum (broadcasted in xmm1)
    vpaddq  %xmm1, %xmm0, %xmm0

    # Store results
    vmovdqu %xmm0, (%rdx)

    # Update running sum = last element of the pair (high 64 bits of xmm0)
    vpsrldq $8, %xmm0, %xmm2        # xmm2 = [0, high64]
    vmovq   %xmm2, %rax             # rax = high64

    # Broadcast new running sum to xmm1
    vmovq   %rax, %xmm1
    vpunpcklqdq %xmm1, %xmm1, %xmm1 # xmm1 = [rax, rax]

    # Advance pointers
    add     $16, %rsi
    add     $16, %rdx

    dec     %rcx
    jnz     .Lpair_loop

.Lodd_check:
    # If n is odd, process the last element
    test    $1, %rdi
    jz      .Ldone

    # Running sum is in xmm1 (low 64 bits)
    vmovq   %xmm1, %rax
    add     (%rsi), %rax            # add last element
    mov     %rax, (%rdx)            # store

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
