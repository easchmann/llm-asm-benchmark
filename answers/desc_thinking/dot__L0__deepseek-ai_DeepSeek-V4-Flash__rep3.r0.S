.globl dot
dot:
    # Inputs:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Output:
    #   xmm0 = result (double)

    xorps   %xmm0, %xmm0          # sum = 0.0

    # If n < 8, jump to scalar loop
    cmp     $8, %rdi
    jl      .Lscalar

    # Vectorized loop processing 4 doubles (32 bytes) at a time
    mov     %rdi, %r8
    shr     $3, %r8               # number of 4-double chunks
    shl     $5, %r8               # each chunk is 32 bytes

    xor     %rax, %rax            # offset = 0

.Lvector_loop:
    vmovupd (%rsi,%rax), %ymm1
    vmovupd (%rdx,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    cmp     %r8, %rax
    jne     .Lvector_loop

    # Reduce the 4 accumulators to a single value
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Check if we processed all elements
    and     $7, %rdi              # remaining = n % 8
    jz      .Ldone                # if zero, done

    # Scalar tail loop for remaining elements
.Lscalar:
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldone:
    ret
