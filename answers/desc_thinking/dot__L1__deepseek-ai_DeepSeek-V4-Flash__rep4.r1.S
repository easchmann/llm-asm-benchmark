.globl dot
.text

dot:
    xorpd   %xmm0, %xmm0          # s = 0.0
    test    %rdi, %rdi
    jle     .Ldone                 # if n <= 0, return 0

    # Try to use AVX2 for larger arrays
    cmp     $4, %rdi
    jl      .Lscalar

    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    xor     %rax, %rax             # i = 0

    # Main AVX2 loop processing 4 doubles per iteration
.Lloop_avx:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rax
    cmp     %rdi, %rax
    jl      .Lloop_avx

    # Reduce ymm1 to scalar and add to xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle remainder: if rax == n, done
    cmp     %rdi, %rax
    je      .Ldone

    # Scalar loop for remaining elements
.Lscalar_remain:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_remain

.Ldone:
    ret

.Lscalar:
    xor     %rax, %rax

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop
    ret
