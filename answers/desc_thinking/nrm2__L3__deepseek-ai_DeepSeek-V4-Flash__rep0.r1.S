    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments: rdi = n, rsi = x
    # Returns: xmm0 = result

    # Use xmm0 as accumulator
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0

    # Loop counter
    xor     %rax, %rax            # i = 0

    # Main loop over all n elements
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1          # x[i]^2
    addsd   %xmm1, %xmm0          # sum += x[i]^2

    inc     %rax
    jmp     .Lloop

.Ldone:
    sqrtsd  %xmm0, %xmm0          # sqrt(sum)
    ret

    .size nrm2, .-nrm2
