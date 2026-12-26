.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (number of elements)
    # RSI = a (input array)
    # RDX = out (output array)

    mov     %rdi, %rcx            # RCX = n
    shr     $1, %rcx              # RCX = n / 2 (number of 128-bit vectors)
    xor     %rax, %rax            # RAX = carry (running sum) = 0
    test    %rcx, %rcx
    jz      .Lodd_check           # If n < 2, skip vector loop

.Lvec_loop:
    movdqu  (%rsi), %xmm0         # Load 2 elements (16 bytes) from a

    # Inclusive scan within the pair: [a0, a1] -> [a0, a0+a1]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1             # XMM1 = [0, a0]
    paddq   %xmm1, %xmm0          # XMM0 = [a0, a0+a1]

    # Add global carry to both elements
    movq    %rax, %xmm1           # XMM1 = [carry, 0]
    punpcklqdq %xmm1, %xmm1       # XMM1 = [carry, carry]
    paddq   %xmm1, %xmm0          # XMM0 = [a0+carry, a0+a1+carry]

    # Store result
    movdqu  %xmm0, (%rdx)

    # Update global carry with last element of the pair
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1             # XMM1 = [0, a0+a1+carry]
    movq    %xmm1, %rax           # RAX = new carry

    # Advance pointers
    add     $16, %rsi
    add     $16, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Lodd_check:
    test    $1, %dil              # Check if original n is odd
    jz      .Ldone
    # Process final element
    mov     (%rsi), %r8           # Load last element
    add     %r8, %rax             # Accumulate
    mov     %rax, (%rdx)          # Store

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
