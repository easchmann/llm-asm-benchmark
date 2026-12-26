    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov %rdi, %r8              # save n
    xor %ecx, %ecx             # i = 0
    pxor %xmm4, %xmm4          # acc0 = 0
    pxor %xmm5, %xmm5          # acc1 = 0

    # Determine number of 4-element vector groups
    mov %rdi, %rax
    shr $2, %rax               # rax = n / 4
    je .Ltail                  # if n < 4, skip vector loop

.Lloop:
    movupd (%rsi,%rcx,8), %xmm0    # x[i], x[i+1]
    movupd 16(%rsi,%rcx,8), %xmm1  # x[i+2], x[i+3]
    mulpd %xmm0, %xmm0
    mulpd %xmm1, %xmm1
    addpd %xmm0, %xmm4
    addpd %xmm1, %xmm5
    add $4, %rcx
    dec %rax
    jne .Lloop

.Ltail:
    # Combine vector accumulators into xmm4: [sum0+sum2, sum1+sum3]
    addpd %xmm5, %xmm4

    # Prepare tail sum (xmm0 = 0) and compute remaining elements
    pxor %xmm0, %xmm0
    mov %r8, %rax
    sub %rcx, %rax             # remaining = n - i
    jz .Lcombine               # if no tail, go to combine

    # Scalar tail loop for remaining 1..3 elements
    lea (%rsi,%rcx,8), %rsi    # rsi = &x[i]
.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    dec %rax
    jne .Ltail_loop

.Lcombine:
    # Combine vector sum (xmm4) and tail sum (xmm0)
    movsd %xmm4, %xmm1         # low quadword
    movhlps %xmm4, %xmm2       # high quadword -> low of xmm2
    addsd %xmm2, %xmm1         # vector sum (scalar)
    addsd %xmm0, %xmm1         # add tail sum
    sqrtsd %xmm1, %xmm0        # compute sqrt
    ret
    .size nrm2, .-nrm2
