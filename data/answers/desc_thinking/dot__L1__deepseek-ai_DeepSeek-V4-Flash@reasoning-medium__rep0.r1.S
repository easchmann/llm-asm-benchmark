.globl dot
.text
dot:
    xorps %xmm0, %xmm0          # sum = 0.0
    xor %ecx, %ecx              # index = 0

.Lloop:
    movsd (%rsi,%rcx,8), %xmm1  # load x[i]
    mulsd (%rdx,%rcx,8), %xmm1  # multiply by y[i]
    addsd %xmm1, %xmm0          # add to sum
    inc %rcx
    dec %rdi
    jnz .Lloop

    ret
