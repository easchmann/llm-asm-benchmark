    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    mov %rdi, %rcx          # rcx = n
    shr $2, %rcx            # rcx = n/4 (number of 4‑double blocks)
    mov %rdi, %r8           # r8 = n
    and $3, %r8             # r8 = n % 4 (remaining elements)

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0.0

    xor %eax, %eax          # i = 0
    test %rcx, %rcx
    jz .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x[i]
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y[i]
    vmulpd %ymm2, %ymm1, %ymm1     # ymm1 = x[i] * y[i]
    vaddpd %ymm1, %ymm0, %ymm0     # acc += product
    add $4, %rax
    dec %rcx
    jnz .Lvector_loop

    # Reduce four vector lanes to one scalar
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # low + high partial sum
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add: xmm0[0] = sum

.Lscalar_start:
    test %r8, %r8
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1     # load x[i]
    mulsd (%rdx,%rax,8), %xmm1     # multiply by y[i]
    addsd %xmm1, %xmm0             # add to result
    inc %rax
    dec %r8
    jnz .Lscalar_loop

.Ldone:
    ret
