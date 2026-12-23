.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    pushq %rbx
    xorq %rbx, %rbx              # running total = 0
    movq %rdi, %rcx              # n
    shrq $2, %rcx                # vector count = n/4
    jz 1f                        # skip vector loop if n < 4
2:  # vector loop (process 4 elements per iteration)
    vmovdqu (%rsi), %ymm0        # load 4 elements from a
    addq $32, %rsi               # advance a pointer
    vpslldq $8, %ymm0, %ymm1     # shift left by 8 bytes (one element)
    vpaddq %ymm1, %ymm0, %ymm0   # add shifted: [a0, a1+a0, a2+a1, a3+a2]
    vpslldq $16, %ymm0, %ymm1    # shift left by 16 bytes (two elements)
    vpaddq %ymm1, %ymm0, %ymm0   # add shifted: inclusive prefix within vector
    vpbroadcastq %rbx, %ymm1     # broadcast running total to all lanes
    vpaddq %ymm1, %ymm0, %ymm0   # add running total
    vmovdqu %ymm0, (%rdx)        # store to out
    addq $32, %rdx               # advance out pointer
    vpextrq $3, %ymm0, %rbx      # extract last element (new running total)
    decq %rcx
    jnz 2b
1:  # scalar remainder (0-3 elements)
    movq %rdi, %rcx
    andq $3, %rcx                # rcx = n % 4
    jz 3f
4:
    movq (%rsi), %rax
    addq %rax, %rbx              # running total += a[i]
    movq %rbx, (%rdx)            # out[i] = running total
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz 4b
3:
    vzeroupper                   # clear upper halves of YMM registers
    popq %rbx
    ret
.size prefix_sum, .-prefix_sum
