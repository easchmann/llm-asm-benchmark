.text
.globl prefix_sum
prefix_sum:
    xorl %r8d, %r8d               # carry = 0
    movq %rdi, %rcx               # rcx = n
    movq %rdi, %r9                # r9 = n
    shrq $2, %r9                  # r9 = number of 4-element blocks
    testq %r9, %r9
    jz   .tail_loop_pre

    vpxor %ymm3, %ymm3, %ymm3     # zero vector for blending

.block_loop:
    vmovdqu (%rsi), %ymm0         # load 4 longs from a

    # Shift right by 1 element (insert zero at lane 0)
    vpermq $0x93, %ymm0, %ymm1    # [a3, a0, a1, a2]
    vpblendq $0x01, %ymm3, %ymm1, %ymm1   # [0, a0, a1, a2]
    vpaddq %ymm0, %ymm1, %ymm1    # S = [a0, a0+a1, a1+a2, a2+a3]

    # Shift right by 2 elements (insert zeros in lanes 0,1)
    vpermq $0x4E, %ymm1, %ymm2    # [S2, S3, S0, S1]
    vpblendq $0x0C, %ymm3, %ymm2, %ymm2   # [0, 0, S0, S1]
    vpaddq %ymm1, %ymm2, %ymm0    # P = [S0, S1, S0+S2, S1+S3] (prefix sums)

    # Broadcast carry and add
    vmovq %r8, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq %ymm0, %ymm4, %ymm0    # out[i] = carry + prefix[i]

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Extract new carry = out[3]
    vextracti128 $1, %ymm0, %xmm5
    vpextrq $1, %xmm5, %r8

    addq $32, %rsi                # advance a
    addq $32, %rdx                # advance out
    decq %r9
    jnz  .block_loop

.tail_loop_pre:
    # remainder = n & 3
    movq %rdi, %rcx
    andq $3, %rcx
    jz   .done

    movq %rcx, %r10
.tail_loop:
    movq (%rsi), %rax             # load a[i]
    addq %r8, %rax                # add carry
    movq %rax, (%rdx)             # store out[i]
    movq %rax, %r8                # update carry
    addq $8, %rsi
    addq $8, %rdx
    decq %r10
    jnz  .tail_loop

.done:
    vzeroupper
    ret
