.globl dot
dot:
    # System V: long n in rdi, const double *x in rsi, const double *y in rdx
    xorps %xmm0, %xmm0          # s = 0.0

    # For n < 4, just do scalar
    cmp $4, %rdi
    jl .Lscalar

    # Vectorized part: process groups of 4
    mov %rdi, %r8               # r8 = n
    shr $2, %r8                 # r8 = number of full vectors (n/4)
    vxorps %ymm1, %ymm1, %ymm1  # vector accumulator = 0
    xor %ecx, %ecx              # index counter (in elements)

.Lvecloop:
    vmovupd (%rsi,%rcx,8), %ymm2   # load 4 x[i]
    vmovupd (%rdx,%rcx,8), %ymm3   # load 4 y[i]
    vfmadd231pd %ymm3, %ymm2, %ymm1 # acc += x*y
    add $4, %ecx
    cmp %r8d, %ecx               # compare with n/4 (in double count)
    jl .Lvecloop

    # Reduce ymm1 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1   # xmm1 = [a0+a2, a1+a3]
    vpermilpd $0b01, %xmm1, %xmm2 # swap high/low
    vaddsd %xmm1, %xmm2, %xmm0   # xmm0 = (a0+a2) + (a1+a3)

    # Remainder: n % 4
    mov %edi, %r8d
    and $3, %r8d                 # n % 4
    test %r8d, %r8d
    jz .Ldone

    # Process the remaining elements starting at index (n - r8d)
    mov %rdi, %rax
    sub %r8, %rax                # start index = n - remainder
    xor %ecx, %ecx
.Lscalar_tail:
    movsd (%rsi,%rax,8), %xmm2   # x[rax]
    mulsd (%rdx,%rax,8), %xmm2   # x[rax]*y[rax]
    addsd %xmm2, %xmm0           # accumulate
    inc %rax
    inc %ecx
    cmp %r8d, %ecx
    jl .Lscalar_tail
    ret

.Lscalar:
    # Pure scalar loop for n < 4
    xor %eax, %eax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm2
    mulsd (%rdx,%rax,8), %xmm2
    addsd %xmm2, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop
    ret

.Ldone:
    ret
