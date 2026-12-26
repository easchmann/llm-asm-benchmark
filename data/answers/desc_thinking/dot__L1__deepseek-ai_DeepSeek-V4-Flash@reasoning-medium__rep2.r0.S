    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0

    mov %rdi, %r8
    shr $2, %r8                   # r8 = n / 4 (number of full vector blocks)
    test %r8, %r8
    jz .Lreduce                   # if n < 4, skip vector loop

.Lloop:
    vmovupd (%rsi), %ymm4         # load 4 doubles from x
    vmovupd (%rdx), %ymm5         # load 4 doubles from y
    vmulpd %ymm4, %ymm5, %ymm4    # multiply elementwise
    vaddpd %ymm0, %ymm4, %ymm0    # accumulate

    add $32, %rsi                 # advance by 4 doubles (32 bytes)
    add $32, %rdx
    dec %r8
    jnz .Lloop

.Lreduce:
    # reduce the 4 partial sums in ymm0 to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1 # extract high 128 bits
    vaddpd %xmm0, %xmm1, %xmm0    # add low and high parts
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal add to get total

    # handle remainder (n % 4)
    mov %rdi, %r8
    and $3, %r8                   # r8 = n & 3
    test %r8, %r8
    jz .Ldone

    xor %r9, %r9
.Lscalar:
    movsd (%rsi, %r9, 8), %xmm4   # load x[i]
    mulsd (%rdx, %r9, 8), %xmm4   # multiply by y[i]
    addsd %xmm4, %xmm0            # accumulate
    inc %r9
    cmp %r8, %r9
    jl .Lscalar

.Ldone:
    vzeroupper                    # clear upper ymm states
    ret
