.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    .cfi_startproc
    # RDI = n (count)
    # RSI = a (input pointer)
    # RDX = out (output pointer)
    # All registers used are caller-saved per System V AMD64 ABI.

    xorq    %r8, %r8          # running_sum = 0
    testq   %rdi, %rdi
    jle     .Ldone            # n >= 1 per spec, but guard anyway

.Lloop:
    cmpq    $2, %rdi
    jl      .Ltail            # fewer than 2 elements left

    # Load two elements (16 bytes) from a
    movdqu  (%rsi), %xmm0     # xmm0 = [a0, a1]

    # Compute inclusive prefix sum of the pair
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1         # xmm1 = [0, a0]
    paddq   %xmm0, %xmm1      # xmm1 = [a0, a0+a1]

    # Add running_sum to both elements
    movq    %r8, %xmm2
    punpcklqdq %xmm2, %xmm2   # xmm2 = [running_sum, running_sum]
    paddq   %xmm2, %xmm1      # xmm1 = [running_sum+a0, running_sum+a0+a1]

    # Store results
    movdqu  %xmm1, (%rdx)

    # Update running_sum = last element of xmm1 (high 64 bits)
    psrldq  $8, %xmm1
    movq    %xmm1, %r8

    # Advance pointers and count
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    jmp     .Lloop

.Ltail:
    # Handle last element if n is odd
    testq   %rdi, %rdi
    jz      .Ldone
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)

.Ldone:
    ret
    .cfi_endproc
.size prefix_sum, .-prefix_sum
