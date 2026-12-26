.text
.global dot
.p2align 4
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # returns sum in xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Zero accumulators (4 YMM registers = 16 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx            # copy n
    shrq    $4, %rcx              # rcx = n / 16 (each loop processes 16 doubles)
    jz      .Ltail_setup

    # Check alignment for aligned loads (32-byte boundary)
    movq    %rsi, %r8
    movq    %rdx, %r9
    andq    $31, %r8
    andq    $31, %r9
    testq   %r8, %r8
    jnz     .Lmisaligned_loop
    testq   %r9, %r9
    jnz     .Lmisaligned_loop

.Laligned_loop:
    # Load 4 vectors from x and y (16 doubles total)
    vmovapd (%rsi), %ymm4
    vmovapd 32(%rsi), %ymm5
    vmovapd 64(%rsi), %ymm6
    vmovapd 96(%rsi), %ymm7

    vmovapd (%rdx), %ymm8
    vmovapd 32(%rdx), %ymm9
    vmovapd 64(%rdx), %ymm10
    vmovapd 96(%rdx), %ymm11

    # Fused multiply-add: accumulator += x * y
    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm9, %ymm5, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3

    addq    $128, %rsi            # advance 16 doubles = 128 bytes
    addq    $128, %rdx
    decq    %rcx
    jnz     .Laligned_loop

.Ltail_setup:
    # Remaining elements: n % 16
    andq    $15, %rdi
    jz      .Lhorizontal_sum

    # Process remainder in chunks of 4 (AVX, 256-bit = 4 doubles)
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = remaining / 4
    jz      .Lscalar_loop

.Lvector_tail_loop:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0   # accumulate into ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_tail_loop

.Lscalar_loop:
    andq    $3, %rdi
    jz      .Lhorizontal_sum

    # Scalar cleanup (1-3 elements)
    vxorpd  %xmm4, %xmm4, %xmm4
.Lscalar:
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar
    vaddsd  %xmm4, %xmm0, %xmm0   # add scalar sum to low lane of ymm0

.Lhorizontal_sum:
    # Reduce 4 YMM accumulators to single scalar in xmm0
    # Step 1: Add high 128 bits to low 128 bits for each YMM
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Step 2: Sum the four XMM registers
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0

    # Step 3: Horizontal add within xmm0 (4 doubles -> 1 double)
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    ret

.Lmisaligned_loop:
    # Same as aligned loop but with unaligned loads
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm9, %ymm5, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lmisaligned_loop
    jmp     .Ltail_setup

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
