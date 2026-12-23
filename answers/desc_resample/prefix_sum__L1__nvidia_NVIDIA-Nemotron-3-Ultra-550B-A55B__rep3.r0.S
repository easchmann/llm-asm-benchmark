.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
.cfi_startproc
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)
    # rax = running sum (s)

    xorq    %rax, %rax            # s = 0
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (vector iterations)
    jz      .L_scalar_entry       # if n < 4, skip vector loop

    # Main vector loop: process 4 elements per iteration (AVX2 256-bit)
    .p2align 4
.L_vector_loop:
    vmovdqu (%rsi), %ymm0         # Load 4 elements from a (unaligned)

    # Inclusive prefix sum within the vector (lanes 0..3)
    # Step 1: Add lane 0->1, 2->3
    vpermq  $0xA0, %ymm0, %ymm1   # ymm1 = [a0, a0, a2, a2]
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Step 2: Add lane 0->2, 1->3
    vpermq  $0x40, %ymm0, %ymm1   # ymm1 = [a0, a0, a0, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum 's' (in rax) to all lanes
    vpbroadcastq %rax, %ymm1      # Broadcast s to all 4 lanes
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 += s

    # Store results to out
    vmovdqu %ymm0, (%rdx)

    # Update running sum 's' with the last element of the vector (lane 3)
    vpextrq $3, %ymm0, %rax       # rax = ymm0[3] (new s)

    # Advance pointers
    addq    $32, %rsi             # a += 4 * 8
    addq    $32, %rdx             # out += 4 * 8

    decq    %rcx
    jnz     .L_vector_loop

.L_scalar_entry:
    # Handle remainder elements (n % 4)
    andq    $3, %rdi              # rdi = n % 4
    jz      .L_done

.L_scalar_loop:
    addq    (%rsi), %rax          # s += a[i]
    movq    %rax, (%rdx)          # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                    # Clean upper YMM state for ABI
    ret
.cfi_endproc
.size prefix_sum, .-prefix_sum
