.text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # RDI = n, RSI = a, RDX = out
    # Running sum in RAX, vector loop counter in RCX, remainder in R8
    xor     %rax, %rax            # running_sum = 0
    mov     %rdi, %rcx
    shr     $2, %rcx              # RCX = n / 4 (number of 4-element chunks)
    mov     %rdi, %r8
    and     $3, %r8               # R8 = n % 4 (remaining elements)
    test    %rcx, %rcx
    jz      .Ltail                # no full vectors

.Lvector_loop:
    # Load 4 elements (two 128-bit loads)
    vmovdqu (%rsi), %xmm0         # a[0], a[1]
    vmovdqu 16(%rsi), %xmm2       # a[2], a[3]

    # Inclusive scan within first pair (xmm0)
    vmovdqa %xmm0, %xmm1
    vpslldq $8, %xmm1, %xmm1      # shift left 64 bits within lane
    vpaddq  %xmm1, %xmm0, %xmm0   # xmm0 = [a0, a0+a1]

    # Inclusive scan within second pair (xmm2)
    vmovdqa %xmm2, %xmm3
    vpslldq $8, %xmm3, %xmm3
    vpaddq  %xmm3, %xmm2, %xmm2   # xmm2 = [a2, a2+a3]

    # Propagate sum of first pair to second pair
    vpextrq $1, %xmm0, %r9        # extract a0+a1
    vpbroadcastq %r9, %xmm1
    vpaddq  %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a1+a2, a0+a1+a2+a3]

    # Add running sum to both pairs
    vpbroadcastq %rax, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpaddq  %xmm1, %xmm2, %xmm2

    # Store results
    vmovdqu %xmm0, (%rdx)
    vmovdqu %xmm2, 16(%rdx)

    # Update running sum from last element of second pair
    vpextrq $1, %xmm2, %rax

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Ltail:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %r9           # load next element
    add     %r9, %rax             # running_sum += element
    mov     %rax, (%rdx)          # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
