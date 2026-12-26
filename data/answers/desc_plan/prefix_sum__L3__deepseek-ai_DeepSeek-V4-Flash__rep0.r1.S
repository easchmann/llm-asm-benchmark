    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %r10d, %r10d           # running total = 0

    # Main vectorized loop for blocks of 4
    mov %rdi, %rcx
    shr $2, %rcx               # rcx = n / 4
    test %rcx, %rcx
    jz .tail_loop

    # Precompute tail base pointers (start of remainder handling)
    mov %rdi, %rax
    and $3, %rax               # remainder = n & 3
    mov %rsi, %r8
    mov %rdx, %r9
    mov %rax, %r11             # keep remainder in r11

    # Tail pointers point to the correct offset if remainder > 0
    mov %rdi, %rax
    sub %r11, %rax             # n - remainder
    shl $3, %rax               # * 8 bytes
    add %rax, %r8
    add %rax, %r9

    # Main loop over full blocks
    # rcx = number of blocks (n/4)
    xor %r10d, %r10d           # running total again (to be safe)
.Lmain_loop:
    # Load 4 longs from a
    vmovdqu (%rsi), %ymm0

    # Intra-block prefix sum
    vpsrldq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrldq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Add running total (broadcast)
    vpbroadcastq %r10, %ymm2
    vpaddq %ymm2, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Update running total: extract element 3 (the last 64-bit lane)
    # Use vextracti128 to get the high 128 bits, then vmovq to get lane 3
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r10

    # Advance pointers by 32 bytes
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lmain_loop

    # Tail loop (handles 0..3 remaining elements)
.tail_loop:
    # r8 points to the beginning of the tail in a
    # r9 points to the beginning of the tail in out
    # r11 holds the number of tail elements

    # If remainder == 0, done
    test %r11, %r11
    jz .done

    # Loop over the tail elements
.Ltail_loop_inner:
    mov (%r8), %rax
    add %rax, %r10             # add to running total
    mov %r10, (%r9)
    add $8, %r8
    add $8, %r9
    dec %r11
    jnz .Ltail_loop_inner

.done:
    ret
    .size prefix_sum, .-prefix_sum
