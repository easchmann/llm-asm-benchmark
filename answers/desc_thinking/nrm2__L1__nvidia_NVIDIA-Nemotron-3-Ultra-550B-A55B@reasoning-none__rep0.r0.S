.text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double*)
    # returns double in xmm0

    testq   %rdi, %rdi
    jle     .Lzero

    pxor    %xmm0, %xmm0        # sum = 0.0 (lower 128 bits)
    pxor    %xmm1, %xmm1        # sum = 0.0 (upper 128 bits)
    pxor    %xmm2, %xmm2        # zero register for vxorpd

    cmpq    $3, %rdi
    jl      .Ltail_loop

    # Check 32-byte alignment for aligned vector loads
    testq   $31, %rsi
    jnz     .Lunaligned_main

.Laligned_main:
    # Main vectorized loop: process 4 doubles (256-bit) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder

.Laligned_loop:
    vmovapd (%rsi), %ymm3       # load 4 doubles (aligned)
    vfmadd231pd %ymm3, %ymm3, %ymm0  # sum += x*x (FMA)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Laligned_loop

    # Horizontal add of ymm0 (4 elements) into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp     .Lsqrt

.Lunaligned_main:
    # Unaligned vectorized loop
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lremainder

.Lunaligned_loop:
    vmovupd (%rsi), %ymm3
    vfmadd231pd %ymm3, %ymm3, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lunaligned_loop

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp     .Lsqrt

.Lremainder:
    # Handle remaining 1-3 elements
    andq    $3, %rdi
    jz      .Lsqrt
    movq    %rdi, %rcx

.Lscalar_loop:
    vmovsd  (%rsi), %xmm3
    vfmadd231sd %xmm3, %xmm3, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Ltail_loop:
    # n is 1, 2, or 3
    movq    %rdi, %rcx
.Lscalar_tail:
    vmovsd  (%rsi), %xmm3
    vfmadd231sd %xmm3, %xmm3, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_tail
    jmp     .Lsqrt

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
