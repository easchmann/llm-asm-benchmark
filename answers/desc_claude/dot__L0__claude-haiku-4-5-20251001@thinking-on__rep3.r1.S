.globl dot
dot:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # rsi = x (pointer to x array of doubles)
    # rdx = y (pointer to y array of doubles)
    # Return value: xmm0 (double)

    xorpd %xmm0, %xmm0             # xmm0 = 0.0
    xor %r9, %r9                   # r9 = 0 (element index)

    cmp $4, %rdi
    jb .Lloop2                     # if n < 4, skip to 2-element loop

    # 4-element vectorized loop (AVX2)
    vpxor %ymm1, %ymm1, %ymm1      # ymm1 = 0 (accumulator)
    mov %rdi, %r8
    shr $2, %r8                    # r8 = n / 4
    xor %rcx, %rcx                 # rcx = iteration counter

.Lloop4:
    cmp %rcx, %r8
    jbe .Lloop2_start

    mov %rcx, %r9
    shl $2, %r9                    # r9 = rcx * 4 (element index)
    vmovupd (%rsi, %r9, 8), %ymm2  # load 4 x values
    vmulpd (%rdx, %r9, 8), %ymm2, %ymm2  # multiply by y values
    vaddpd %ymm2, %ymm1, %ymm1    # accumulate

    inc %rcx
    jmp .Lloop4

.Lloop2_start:
    # Reduce ymm1 (4 doubles) to xmm0 (2 doubles)
    vextractf128 $1, %ymm1, %xmm2  # extract upper 128 bits
    vaddpd %xmm2, %xmm1, %xmm0     # add to lower 128 bits

    mov %rcx, %r9
    shl $2, %r9                    # r9 = element index

.Lloop2:
    # 2-element loop
    lea 1(%r9), %r10               # r10 = r9 + 1
    cmp %r10, %rdi
    jbe .Lloop1_start              # jump if r9 + 1 >= n

    movupd (%rsi, %r9, 8), %xmm1
    mulpd (%rdx, %r9, 8), %xmm1
    addpd %xmm1, %xmm0

    add $2, %r9
    jmp .Lloop2

.Lloop1_start:
    # Reduce xmm0 from [a, b] to scalar a+b
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0

.Lloop1:
    # 1-element loop
    cmp %r9, %rdi
    jbe .Ldone

    movsd (%rsi, %r9, 8), %xmm1
    mulsd (%rdx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0

    inc %r9
    jmp .Lloop1

.Ldone:
    ret
