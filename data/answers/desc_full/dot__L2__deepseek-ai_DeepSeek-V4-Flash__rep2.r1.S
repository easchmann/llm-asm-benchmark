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

    # Check if n >= 4 to use vectorized loop
    cmp     $4, %rdi
    jl      .scalar_loop

    # Use two accumulators for ILP
    vxorpd  %ymm1, %ymm1, %ymm1   # acc1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # acc2 = 0

    # Process 8 at a time
    mov     %rdi, %r8
    shr     $3, %r8               # number of 8-element blocks
    test    %r8, %r8
    jz      .process4

    mov     %rsi, %rax            # rax = x pointer
    mov     %rdx, %rcx            # rcx = y pointer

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
    vaddpd  %ymm2, %ymm1, %ymm1   # combine two accumulators
    vextractf128 $1, %ymm1, %xmm3  # high 128 bits
    vaddpd  %xmm3, %xmm1, %xmm1    # reduce to xmm1

    # Remaining elements after 8-blocks: n % 8
    mov     %rdi, %r8
    and     $7, %r8
    test    %r8, %r8
    jz      .final

    # Use scalar for remaining
    mov     %rax, %rsi            # update x pointer
    mov     %rcx, %rdx            # update y pointer

.process4:
    # Check if we can do 4 at a time
    cmp     $4, %rdi
    jl      .scalar_loop

    # Process 4 at a time (handles at least 4 remaining)
    mov     %rsi, %rax
    mov     %rdx, %rcx
    mov     %rdi, %r8
    and     $3, %r8               # remaining after 4-blocks

    vxorpd  %ymm3, %ymm3, %ymm3   # temp accumulator

    # Process 4-element blocks
    mov     %rdi, %r9
    shr     $2, %r9               # number of 4-element blocks
    test    %r9, %r9
    jz      .scalar_loop4

    .align 16
.Lloop4:
    vmovupd (%rax), %ymm4         # load 4 doubles from x
    vmovupd (%rcx), %ymm5         # load 4 doubles from y
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $32, %rax
    add     $32, %rcx
    dec     %r9
    jnz     .Lloop4

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1

    # Handle remaining elements after 4-blocks
    mov     %rdi, %r8
    and     $3, %r8
    test    %r8, %r8
    jz      .final

    # Update pointers for scalar
    mov     %rax, %rsi
    mov     %rcx, %rdx

.scalar_loop4:
    # Scalar loop for remaining elements
    mov     %r8, %r9
    xorps   %xmm2, %xmm2
    mov     %rsi, %rax
    mov     %rdx, %rcx

.align 16
.Lscalar:
    movsd   (%rax), %xmm3
    mulsd   (%rcx), %xmm3
    addsd   %xmm3, %xmm2
    add     $8, %rax
    add     $8, %rcx
    dec     %r9
    jnz     .Lscalar

    addsd   %xmm2, %xmm1

.final:
    vaddsd  %xmm1, %xmm0, %xmm0
    ret

.scalar_loop:
    # All scalar
    mov     %rsi, %rax
    mov     %rdx, %rcx
    mov     %rdi, %r8
    xorps   %xmm1, %xmm1

.align 16
.Lscalar_all:
    movsd   (%rax), %xmm2
    mulsd   (%rcx), %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rax
    add     $8, %rcx
    dec     %r8
    jnz     .Lscalar_all

    vaddsd  %xmm1, %xmm0, %xmm0
    ret

    .size dot, .-dot
