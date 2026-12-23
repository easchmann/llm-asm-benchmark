.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %rax, %rax            # running_sum = 0
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n / 4 (number of 4-element chunks)
    mov %rdi, %r10
    and $3, %r10              # r10 = n % 4 (remainder elements)
    test %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    # Load 4 elements (32 bytes) into ymm0
    vmovdqu (%rsi), %ymm0
    # Low half is in xmm0, extract high half to xmm1
    vextractf128 $1, %ymm0, %xmm1   # high 2 elements

    # Inclusive scan on low half (xmm0 = [a0, a1] -> [a0, a0+a1])
    vmovdqa %xmm0, %xmm2
    vpslldq $8, %xmm2, %xmm2
    vpaddq %xmm2, %xmm0, %xmm0

    # Inclusive scan on high half (xmm1 = [a2, a3] -> [a2, a2+a3])
    vmovdqa %xmm1, %xmm2
    vpslldq $8, %xmm2, %xmm2
    vpaddq %xmm2, %xmm1, %xmm1

    # Compute total_chunk = a0+a1+a2+a3 from scanned values
    vpaddq %xmm1, %xmm0, %xmm2      # xmm2 = [a0+a2, a0+a1+a2+a3]
    vpsrldq $8, %xmm2, %xmm2        # shift high 64 bits to low
    vmovq %xmm2, %r8                # r8 = total_chunk

    # Add running_sum to low half
    vmovq %rax, %xmm3               # xmm3 = running_sum in low lane
    vpunpcklqdq %xmm3, %xmm3, %xmm3 # xmm3 = [running_sum, running_sum]
    vpaddq %xmm3, %xmm0, %xmm0      # xmm0 = [running_sum+a0, running_sum+a0+a1]

    # Broadcast (running_sum + a0+a1) to both lanes of xmm4
    vmovdqa %xmm0, %xmm4
    vpsrldq $8, %xmm4, %xmm4        # xmm4 = [running_sum+a0+a1, 0]
    vpunpcklqdq %xmm4, %xmm4, %xmm4 # xmm4 = [running_sum+a0+a1, running_sum+a0+a1]

    # Add to high half
    vpaddq %xmm4, %xmm1, %xmm1      # xmm1 = [running_sum+a0+a1+a2, running_sum+a0+a1+a2+a3]

    # Update running_sum for next chunk
    add %r8, %rax

    # Store results
    vmovdqu %xmm0, (%rdx)
    vmovdqu %xmm1, 16(%rdx)

    # Advance pointers
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lvector_loop

.Lscalar_loop:
    test %r10, %r10
    jz .Lreturn
    mov (%rsi), %r11
    add %r11, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r10
    jnz .Lscalar_loop

.Lreturn:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
