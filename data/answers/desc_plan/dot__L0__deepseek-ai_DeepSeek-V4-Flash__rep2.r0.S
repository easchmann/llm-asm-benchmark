.globl dot
dot:
    xorps %xmm0, %xmm0           # clear accumulator (for scalar tail)
    movq %rdi, %r8               # r8 = n
    shrq $2, %r8                 # r8 = n / 4 (chunk count)
    testq %r8, %r8
    jz .tail                     # if n < 4, skip vector loop

    movq %rdi, %r9               # r9 = n
    andq $-4, %r9                # r9 = n & ~3  (vector end index)
    xorl %ecx, %ecx              # i = 0
    vxorps %ymm0, %ymm0, %ymm0   # vector accumulator = 0

.vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %r9, %rcx
    jl .vector_loop

    # reduce ymm0 to xmm0 (sum of 4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.tail:
    # scalar tail for remaining (rcx .. n-1)
    cmpq %rdi, %rcx
    jge .done
.tail_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %rdi, %rcx
    jl .tail_loop
.done:
    ret
