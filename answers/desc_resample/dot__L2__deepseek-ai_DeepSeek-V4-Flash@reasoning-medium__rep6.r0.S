.globl dot
dot:
    # rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # returns double in xmm0

    # Initialize accumulators to 0
    vxorpd %ymm0, %ymm0, %ymm0   # sum0 = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sum1 = 0

    # Compute n8 = n & ~7 (multiple of 8)
    mov %rdi, %r9
    and $-8, %r9
    test %r9, %r9
    jz .Lno8

    # Main loop: process 8 elements per iteration
    xor %ecx, %ecx               # i = 0
.Lloop8:
    # x[i..i+3] * y[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0

    # x[i+4..i+7] * y[i+4..i+7]
    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1

    add $8, %rcx
    cmp %r9, %rcx
    jne .Lloop8

.Lno8:
    # Check if there is a block of 4 remaining
    mov %rdi, %r8
    and $4, %r8
    jz .Lno4

    # Process 4 more elements at index r9
    vmovupd (%rsi,%r9,8), %ymm2
    vmovupd (%rdx,%r9,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    add $4, %r9

.Lno4:
    # Scalar remainder: count = n - r9 (0..3)
    mov %rdi, %r8
    sub %r9, %r8
    test %r8, %r8
    jz .Ldone

    # Scalar loop for last 0..3 elements
.Lscalar:
    vmovsd (%rsi,%r9,8), %xmm2
    vmovsd (%rdx,%r9,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0   # add to low lane of sum0
    add $1, %r9
    dec %r8
    jnz .Lscalar

.Ldone:
    # Combine sum0 and sum1
    vaddpd %ymm0, %ymm1, %ymm0

    # Horizontal sum of the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # now xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total sum

    vzeroupper
    ret
