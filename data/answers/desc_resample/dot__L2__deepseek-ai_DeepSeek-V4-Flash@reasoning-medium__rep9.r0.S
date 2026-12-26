    .text
    .globl dot
    .type dot, @function
dot:
    # dot(long n, const double *x, const double *y)
    # System V AMD64: rdi=n, rsi=x, rdx=y, return in xmm0

    xorl %ecx, %ecx              # i = 0 (element index)
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator ymm0 = 0

    movq %rdi, %rax
    shrq $2, %rax                # rax = n / 4 (full 4-element groups)
    jz .Lhandle_rem              # if no groups, go to scalar remainder

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # load y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 # ymm0 += ymm1 * ymm2
    addq $4, %rcx
    decq %rax
    jnz .Lloop4

    # Horizontal reduction of ymm0 to a scalar double
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = low + high (two doubles)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [high, high] (low = high)
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 = low + high

.Lhandle_rem:
    # Process remaining elements (n % 4) with scalar instructions
    movq %rdi, %rax
    andl $3, %eax
    jz .Ldone

.Lrem_loop:
    cmpq %rdi, %rcx                # if i >= n, done
    jge .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1  # x[i] * y[i]
    vaddsd %xmm1, %xmm0, %xmm0     # sum += x[i] * y[i]
    incq %rcx
    jmp .Lrem_loop

.Ldone:
    vzeroupper                     # avoid AVX/SSE transition penalties
    ret
    .size dot, .-dot
