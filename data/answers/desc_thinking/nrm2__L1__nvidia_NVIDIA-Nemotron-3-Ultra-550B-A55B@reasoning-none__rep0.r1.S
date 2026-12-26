.text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double*)
    # returns double in xmm0

    testq   %rdi, %rdi
    jle     .Lzero

    vxorpd  %ymm0, %ymm0, %ymm0        # sum vector = 0.0 (ymm0)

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
    vmovapd (%rsi), %ymm1       # load 4 doubles (aligned)
    vfmadd231pd %ymm1, %ymm1, %ymm0  # sum += x*x (FMA)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Laligned_loop

    jmp     .Lhorizontal_sum

.Lunaligned_main:
    # Unaligned vectorized loop
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lremainder

.Lunaligned_loop:
    vmovupd (%rsi), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lunaligned_loop

.Lhorizontal_sum:
    # Horizontal sum of ymm0 (4 elements) into xmm0 low
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low (xmm0 = xmm0[0]+xmm1[0], xmm0[1]+xmm1[1])
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: xmm0[0] = xmm0[0]+xmm0[1]; xmm0[1] = xmm0[0]+xmm0[1] (redundant but ok)
    # Now xmm0[0] holds the total sum of the vectorized part.

.Lremainder:
    # Handle remaining 1-3 elements
    andq    $3, %rdi
    jz      .Lsqrt
    movq    %rdi, %rcx

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0  # sum += x*x (scalar, adds to low 64 bits of xmm0)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Ltail_loop:
    # n is 1, 2, or 3
    vxorpd  %xmm0, %xmm0, %xmm0    # ensure xmm0 is zeroed for scalar tail
    movq    %rdi, %rcx
.Lscalar_tail:
    vmovsd  (%rsi), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_tail
    jmp     .Lsqrt

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
