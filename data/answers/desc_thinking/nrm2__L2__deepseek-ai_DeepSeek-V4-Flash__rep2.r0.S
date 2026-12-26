.globl nrm2
nrm2:
    xor %rax, %rax              # zero out accumulator index
    xorpd %xmm0, %xmm0          # zero sum of squares accumulator
    # Handle n >= 1, loop over elements
.Lloop:
    cmp %rax, %rdi              # if (i >= n) break
    jle .Ldone
    movsd (%rsi,%rax,8), %xmm1  # load x[i]
    mulsd %xmm1, %xmm1          # x[i] * x[i]
    addsd %xmm1, %xmm0          # sum += x[i]^2
    inc %rax                    # i++
    jmp .Lloop
.Ldone:
    sqrtsd %xmm0, %xmm0         # sqrt(sum)
    ret
