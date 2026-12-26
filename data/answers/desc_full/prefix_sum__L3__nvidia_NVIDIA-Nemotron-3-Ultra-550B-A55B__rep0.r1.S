.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %rax, %rax            # index = 0
    xor %rcx, %rcx            # cumulative sum = 0
    mov %rdi, %r8
    and $-4, %r8              # r8 = n_vec (largest multiple of 4 <= n)
    test %r8, %r8
    je .Lscalar_loop          # no full vectors

.Lvec_loop:
    vmovdqu (%rsi, %rax, 8), %ymm0        # load 4 elements
    # Inclusive scan within vector (two 128-bit lanes)
    vpsrldq $8, %ymm0, %ymm1              # shift right by 8 bytes within each lane
    vpaddq %ymm1, %ymm0, %ymm0            # ymm0 = [a0, a0+a1, a2, a2+a3]
    # Cross-lane: add last element of low lane to high lane
    vextracti128 $0, %ymm0, %xmm2         # xmm2 = low lane [a0, a0+a1]
    vpunpckhqdq %xmm2, %xmm2, %xmm1       # xmm1 = [a0+a1, a0+a1] (duplicate high qword)
    vextracti128 $1, %ymm0, %xmm2         # xmm2 = high lane [a2, a2+a3]
    vpaddq %xmm1, %xmm2, %xmm2            # xmm2 = [a0+a1+a2, a0+a1+a2+a3]
    vinserti128 $1, %xmm2, %ymm0, %ymm0   # ymm0 = full scan [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    # Add cumulative sum from previous vectors
    vmovq %rcx, %xmm1                     # move cumulative sum to xmm1
    vpbroadcastq %xmm1, %ymm1             # broadcast to all 4 lanes
    vpaddq %ymm1, %ymm0, %ymm0            # add cumulative sum
    # Store results
    vmovdqu %ymm0, (%rdx, %rax, 8)
    # Update cumulative sum to last element of this vector (lane 3)
    vextracti128 $1, %ymm0, %xmm1         # xmm1 = high lane [sum2, sum3]
    vpsrldq $8, %xmm1, %xmm1              # xmm1 = [0, sum3]
    vmovq %xmm1, %rcx                     # rcx = sum3
    # Next vector
    add $4, %rax
    cmp %r8, %rax
    jl .Lvec_loop

.Lscalar_loop:
    cmp %rdi, %rax
    jge .Lend
    mov (%rsi, %rax, 8), %r9
    add %r9, %rcx
    mov %rcx, (%rdx, %rax, 8)
    inc %rax
    jmp .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
