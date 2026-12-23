    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)

    vxorpd  %ymm0, %ymm0, %ymm0      # result accumulator = 0.0 (in ymm0)
    xor     %eax, %eax               # loop index (i) = 0

    # If n < 8, just do scalar loop
    cmp     $8, %rdi
    jl      .Lscalar_loop

    # Process 8 doubles at a time using AVX2
    # Compute number of 8-element blocks
    mov     %rdi, %r8
    shr     $3, %r8                  # r8 = n / 8

    # Use separate accumulators to avoid dependencies
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator 2

    # Process main blocks (8 at a time, unrolled by 2)
.Lvector_loop:
    # Process first 4 doubles
    vmovupd (%rsi,%rax,8), %ymm3    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm4    # y[i..i+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # Process next 4 doubles
    vmovupd 32(%rsi,%rax,8), %ymm3  # x[i+4..i+7]
    vmovupd 32(%rdx,%rax,8), %ymm4  # y[i+4..i+7]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    # Advance index by 8
    add     $8, %eax
    dec     %r8
    jnz     .Lvector_loop

    # Combine accumulators
    vaddpd  %ymm2, %ymm1, %ymm1

    # Reduce vector to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1    # xmm1[0] = sum of all
    vmovapd %xmm1, %xmm0           # move to result

    # Handle remaining elements (0 to 7)
    mov     %rdi, %r8
    and     $7, %r8                # r8 = n % 8
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %eax
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    ret
    .size dot, .-dot
