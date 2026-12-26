    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0       # accumulator = 0.0

    # Number of 4-element vector chunks
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lskip_vec

.Lvec_loop:
    vmovupd (%rsi), %ymm1             # load 4 doubles from x
    vmovupd (%rdx), %ymm2             # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1        # multiply corresponding elements
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lvec_loop

.Lskip_vec:
    # Reduce the 4-lane vector to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0        # add low + high (two partial sums)
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add to get final sum

    # Scalar remainder (n % 4)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .Ldone

.Lrem_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lrem_loop

.Ldone:
    ret
.size dot, .-dot
