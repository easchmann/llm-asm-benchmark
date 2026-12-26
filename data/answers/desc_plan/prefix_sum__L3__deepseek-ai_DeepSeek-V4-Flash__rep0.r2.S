    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %r10, %r10             # running total = 0 (full 64-bit zero)

    # Main vectorized loop for blocks of 4
    mov %rdi, %rcx
    shr $2, %rcx               # rcx = n / 4
    test %rcx, %rcx
    jz .tail_loop

    # Precompute tail base pointers
    mov %rdi, %rax
    and $3, %rax               # remainder = n & 3
    mov %rsi, %r8
    mov %rdx, %r9
    mov %rax, %r11             # keep remainder in r11

    # Only adjust tail pointers if remainder > 0
    test %r11, %r11
    jz .main_loop_setup        # if remainder is 0, skip pointer adjustment

    # Tail pointers point to the correct offset
    mov %rdi, %rax
    sub %r11, %rax             # n - remainder
    shl $3, %rax               # * 8 bytes
    add %rax, %r8
    add %rax, %r9

    jmp .main_loop_setup

    .align 16
.main_loop_setup:
    # Main loop over full blocks
    # rcx = number of blocks (n/4)
    xor %r10, %r10             # running total = 0 (full 64-bit)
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
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r10

    # Advance pointers by 32 bytes
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lmain_loop

.tail_loop:
    # r8 points to the beginning of the tail in a (or unmodified a if no tail)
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
    vzeroupper                 # avoid AVX-SSE transition penalties
    ret
    .size prefix_sum, .-prefix_sum
