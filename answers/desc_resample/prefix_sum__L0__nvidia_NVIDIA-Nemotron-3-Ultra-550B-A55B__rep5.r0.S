.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input pointer)
    # rdx = out (output pointer)

    # Initialize constants and carry
    vpxor   %xmm2, %xmm2, %xmm2          # xmm2 = zero vector
    xor     %rax, %rax                   # rax = carry = 0
    vpbroadcastq %rax, %xmm3             # xmm3 = [carry, carry] = [0, 0]

    mov     %rdi, %rcx
    shr     %rcx                         # rcx = n / 2 (number of pairs)
    je      .L_odd_check                 # If n < 2, skip vector loop

    # Main loop: process 4 pairs (8 elements) per iteration
    .p2align 4
.L_loop4:
    # Pair 1
    vmovdqu (%rsi), %xmm0
    vpalignr $8, %xmm2, %xmm0, %xmm1     # xmm1 = [0, a0]
    vpaddq  %xmm1, %xmm0, %xmm0          # xmm0 = [a0, a0+a1]
    vpaddq  %xmm3, %xmm0, %xmm0          # Add carry_in
    vmovdqu %xmm0, (%rdx)
    vpextrq $1, %xmm0, %rax              # Extract new carry (high 64 bits)
    vpbroadcastq %rax, %xmm3             # Broadcast new carry
    add     $16, %rsi
    add     $16, %rdx

    # Pair 2
    vmovdqu (%rsi), %xmm0
    vpalignr $8, %xmm2, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpaddq  %xmm3, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx)
    vpextrq $1, %xmm0, %rax
    vpbroadcastq %rax, %xmm3
    add     $16, %rsi
    add     $16, %rdx

    # Pair 3
    vmovdqu (%rsi), %xmm0
    vpalignr $8, %xmm2, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpaddq  %xmm3, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx)
    vpextrq $1, %xmm0, %rax
    vpbroadcastq %rax, %xmm3
    add     $16, %rsi
    add     $16, %rdx

    # Pair 4
    vmovdqu (%rsi), %xmm0
    vpalignr $8, %xmm2, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpaddq  %xmm3, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx)
    vpextrq $1, %xmm0, %rax
    vpbroadcastq %rax, %xmm3
    add     $16, %rsi
    add     $16, %rdx

    sub     $4, %rcx
    ja      .L_loop4                     # Jump if rcx > 0 (unsigned)

    # Process remaining pairs (0 to 3)
    test    %rcx, %rcx
    jz      .L_odd_check
.L_loop1:
    vmovdqu (%rsi), %xmm0
    vpalignr $8, %xmm2, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpaddq  %xmm3, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx)
    vpextrq $1, %xmm0, %rax
    vpbroadcastq %rax, %xmm3
    add     $16, %rsi
    add     $16, %rdx
    dec     %rcx
    jnz     .L_loop1

    # Handle last element if n is odd
.L_odd_check:
    test    $1, %rdi
    jz      .L_done
    mov     (%rsi), %r8                  # Load last element
    add     %rax, %r8                    # Add final carry
    mov     %r8, (%rdx)                  # Store result

.L_done:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
