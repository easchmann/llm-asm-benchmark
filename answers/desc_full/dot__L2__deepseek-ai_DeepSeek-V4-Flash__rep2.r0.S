    .text
    .globl dot
    .type dot, @function

dot:
    # System V AMD64 ABI:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # returns xmm0 = dot product

    xorps   %xmm0, %xmm0          # accumulator = 0.0

    # Use AVX2 to process 4 doubles at a time
    vzeroall                      # zero all ymm registers

    # Check if n >= 8 to use vectorized loop (4 per iteration)
    cmp     $8, %rdi
    jl      .scalar_loop

    # Align? Not required, but we'll copy pointers
    mov     %rsi, %rax            # rax = x pointer
    mov     %rdx, %rcx            # rcx = y pointer
    mov     %rdi, %r8             # r8 = n

    # Process 8 at a time using two accumulators for ILP
    shr     $3, %r8               # number of 8-element blocks
    test    %r8, %r8
    jz      .check_remaining

    vxorpd  %ymm1, %ymm1, %ymm1   # acc1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # acc2 = 0

    .align 16
.Lloop8:
    vmovupd (%rax), %ymm3         # load 4 doubles from x
    vmovupd (%rcx), %ymm4         # load 4 doubles from y
    vmulpd  %ymm3, %ymm4, %ymm3   # multiply
    vaddpd  %ymm3, %ymm1, %ymm1   # accumulate

    vmovupd 32(%rax), %ymm3       # load next 4 from x
    vmovupd 32(%rcx), %ymm4       # load next 4 from y
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    add     $64, %rax             # advance x by 8 doubles
    add     $64, %rcx             # advance y by 8 doubles
    dec     %r8
    jnz     .Lloop8

    # Combine accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2  # high 128
    vaddpd  %xmm2, %xmm1, %xmm1    # combine
    vaddpd  %xmm1, %xmm0, %xmm0    # add to final

    # Handle remaining elements (0..7)
.check_remaining:
    mov     %rdi, %r8
    and     $7, %r8               # r8 = n % 8
    test    %r8, %r8
    jz      .done

.scalar_loop:
    # scalar loop for leftovers (or if n<8)
    vxorpd  %xmm1, %xmm1, %xmm1   # temp
    mov     %rsi, %rax
    mov     %rdx, %rcx
    mov     %rdi, %r8

.align 16
.Lscalar:
    movsd   (%rax), %xmm2
    mulsd   (%rcx), %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rax
    add     $8, %rcx
    dec     %r8
    jnz     .Lscalar

    addsd   %xmm1, %xmm0

.done:
    ret
    .size dot, .-dot
