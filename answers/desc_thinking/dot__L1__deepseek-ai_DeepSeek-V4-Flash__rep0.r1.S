.globl dot
dot:
    # System V: long n in rdi, const double *x in rsi, const double *y in rdx
    xorps %xmm0, %xmm0          # s = 0.0

    # Check if n >= 4 for vectorization
    cmp $4, %rdi
    jl .Lscalar

    # Main vectorized loop using AVX2 (4 doubles per iteration)
    mov %rdi, %r8               # r8 = n
    shr $2, %r8                 # r8 = n / 4 (number of full vectors)
    test %r8, %r8
    jz .Lscalar

    vxorps %ymm1, %ymm1, %ymm1  # clear vector accumulator
    xor %ecx, %ecx              # i = 0

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm2   # load 4 x[i]
    vmovupd (%rdx,%rcx,8), %ymm3   # load 4 y[i]
    vfmadd231pd %ymm3, %ymm2, %ymm1 # acc += x*y
    add $4, %ecx
    cmp %r8d, %ecx
    jl .Lloop

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1   # combine high and low halves
    vpermilpd $0b01, %xmm1, %xmm2 # swap upper/lower doubles
    vaddsd %xmm1, %xmm2, %xmm0   # s += xmm1[0] + xmm1[1]

    # Handle remainder
    mov %edi, %r8d
    and $3, %r8d                 # n % 4
    test %r8d, %r8d
    jz .Ldone
    # Adjust pointers and count for scalar tail
    mov %rdi, %r9
    shr $2, %r9
    shl $3, %r9                  # byte offset of vectorized part
    add %r9, %rsi
    add %r9, %rdx
    mov %r8d, %ecx               # loop counter for tail
    jmp .Lscalar_tail

.Lscalar:
    xorps %xmm1, %xmm1           # temp accumulator
    xor %eax, %eax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm2   # x[i]
    mulsd (%rdx,%rax,8), %xmm2   # x[i] * y[i]
    addsd %xmm2, %xmm1
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop
    addsd %xmm1, %xmm0           # add scalar result
    ret

.Lscalar_tail:
    xor %eax, %eax
.Lscalar_tail_loop:
    movsd (%rsi,%rax,8), %xmm2   # x[i]
    mulsd (%rdx,%rax,8), %xmm2   # x[i] * y[i]
    addsd %xmm2, %xmm0           # add to accumulator directly
    inc %rax
    cmp %ecx, %eax
    jl .Lscalar_tail_loop
    ret

.Ldone:
    ret
