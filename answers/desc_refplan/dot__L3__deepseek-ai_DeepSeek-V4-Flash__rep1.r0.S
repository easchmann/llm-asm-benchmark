    .text
    .globl  dot
    .type   dot, @function

dot:
    # Check if n < 4, if so skip vector loop
    cmp     $4, %rdi
    jl      .Lscalar_only

    # Vector loop setup
    mov     %rdi, %rax
    and     $-4, %rax           # rax = n & -4 (largest multiple of 4 <= n)
    xor     %ecx, %ecx          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0   # add to accumulator
    add     $4, %ecx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1  # extract upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add to lower 128 bits
    vmovddup %xmm0, %xmm1          # duplicate low quadword
    vaddsd  %xmm1, %xmm0, %xmm0    # add lanes 0 and 1
    vmovhlps %xmm0, %xmm0, %xmm1   # get lanes 2 and 3
    vaddsd  %xmm1, %xmm0, %xmm0    # add result to scalar

    # Scalar loop for remaining elements
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1   # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1  # multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0    # add to result
    inc     %ecx
    jmp     .Lscalar_loop

.Lscalar_only:
    # Handle n < 4 case
    vxorpd  %xmm0, %xmm0, %xmm0    # result = 0
    xor     %ecx, %ecx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
