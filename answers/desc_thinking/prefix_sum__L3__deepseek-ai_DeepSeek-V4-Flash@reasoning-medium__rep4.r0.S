.text
.globl prefix_sum
prefix_sum:
    xorq %rcx, %rcx              # carry = 0
    cmpq $4, %rdi
    jl  .Lscalar

.Lvector:                        # main loop; process 4 elements at a time
    vmovups (%rsi), %ymm0        # load 4 longs
    vpslldq $8, %ymm0, %ymm1     # shift left by 1 element -> [0,a0,a1,a2]
    vpaddq %ymm0, %ymm1, %ymm0   # [a0,a0+a1,a1+a2,a2+a3]
    vpslldq $16, %ymm0, %ymm1    # shift left by 2 elements -> [0,0,a0,a0+a1]
    vpaddq %ymm0, %ymm1, %ymm0   # prefix sum within chunk
    vmovq %rcx, %xmm1
    vpbroadcastq %xmm1, %ymm1    # broadcast carry to all lanes
    vpaddq %ymm0, %ymm1, %ymm0   # add carry to all elements
    vmovups %ymm0, (%rdx)        # store result
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rcx      # update carry = last element
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector

.Lscalar:
    testq %rdi, %rdi
    jz   .Ldone
.Lscalar_loop:                   # handle remaining elements
    movq (%rsi), %rax
    addq %rax, %rcx
    movq %rcx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz  .Lscalar_loop

.Ldone:
    ret
