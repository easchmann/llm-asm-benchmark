    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)

    xorps   %xmm0, %xmm0          # result accumulator = 0.0
    xor     %eax, %eax            # loop index (i) = 0

    # If n < 4, just do scalar loop
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # We'll process 4 doubles at a time using AVX2
    vzeroall                     # set all ymm registers to zero

    # Compute number of 4-element blocks
    mov     %rdi, %r8
    shr     $2, %r8              # r8 = n / 4

    # Accumulate into ymm1
    vxorpd  %ymm1, %ymm1, %ymm1  # vector accumulator

    # Process main blocks
.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rax,8), %ymm2    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3    # y[i..i+3]

    # multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    # Advance index
    add     $4, %eax
    dec     %r8
    jnz     .Lvector_loop

    # Reduce vector to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum of all

    # Set scalar accumulator
    vmovapd %xmm1, %xmm0          # move from xmm1 to xmm0

    # Handle remaining elements (0 to 3)
    mov     %rdi, %r8
    and     $3, %r8               # r8 = n % 4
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
