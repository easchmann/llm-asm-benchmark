/* prefix_sum: computes inclusive prefix sums over an array of longs */
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    xorl %r9d, %r9d              # S = 0 (running total)

.Lloop4:
    cmpq $4, %rdi                # while (n >= 4)
    jl .Lremainder

    vmovdqu (%rsi), %ymm0        # load a[i]..a[i+3]

    # compute lane‑wise prefix (within each 128‑bit lane)
    vpslldq $8, %ymm0, %ymm1     # [0, x0, 0, x2]
    vpaddq  %ymm0, %ymm1, %ymm1  # [x0, x0+x1, x2, x2+x3]

    # fix the cross‑lane carry
    vextracti128 $1, %ymm1, %xmm0   # high lane [x2, x2+x3]
    vextracti128 $0, %ymm1, %xmm1   # low lane  [x0, x0+x1]
    vpextrq $1, %xmm1, %r8          # r8 = x0+x1 (sum of low lane)
    vmovq %r8, %xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2 # broadcast to [carry, carry]
    vpaddq %xmm2, %xmm0, %xmm0      # high lane becomes [carry+x2, carry+x2+x3]
    vinserti128 $1, %xmm0, %ymm1, %ymm2  # ymm2 = [x0, x0+x1, carry+x2, carry+x2+x3]

    # add running total S to all four elements
    vpbroadcastq %r9, %ymm3        # broadcast S
    vpaddq %ymm3, %ymm2, %ymm2     # ymm2 = S + prefix

    vmovdqu %ymm2, (%rdx)          # store four results

    # update S = last element of block (which is S + sum of whole block)
    vextracti128 $1, %ymm2, %xmm4
    vpextrq $1, %xmm4, %r9

    addq $32, %rsi                 # advance a
    addq $32, %rdx                 # advance out
    subq $4, %rdi                  # n -= 4
    jmp .Lloop4

.Lremainder:
    testq %rdi, %rdi
    jle .Ldone

.Lloop1:
    movq (%rsi), %rax
    addq %rax, %r9
    movq %r9, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop1

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
