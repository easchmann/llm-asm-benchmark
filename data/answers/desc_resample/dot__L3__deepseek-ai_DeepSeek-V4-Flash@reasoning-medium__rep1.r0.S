    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0

    # Process vectors of 4 doubles
.Lloop:
    cmp $4, %rdi
    jl .Ltail_start

    vmovupd (%rsi), %ymm1           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1      # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0      # accumulate

    add $32, %rsi                   # advance by 32 bytes (4 doubles)
    add $32, %rdx
    sub $4, %rdi
    jmp .Lloop

    # Reduce the vector accumulator to a scalar
.Ltail_start:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # add high and low halves (two doubles)
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # swap the two doubles
    vaddsd %xmm1, %xmm0, %xmm0      # add them to get final sum

    # Handle remaining elements (0..3) with scalar code
    test %rdi, %rdi
    jz .Ldone

.Ltail_loop:
    movsd (%rsi), %xmm1             # load 1 double from x
    movsd (%rdx), %xmm2             # load 1 double from y
    mulsd %xmm1, %xmm2              # xmm2 *= xmm1
    addsd %xmm2, %xmm0              # accumulate
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Ltail_loop

.Ldone:
    ret
    .size dot, .-dot
