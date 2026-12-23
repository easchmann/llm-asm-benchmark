.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return: xmm0 = dot product (double)

    testq   %rdi, %rdi
    jle     .Lreturn_zero       # n <= 0 (though spec says n >= 1)

    vxorpd  %ymm0, %ymm0, %ymm0 # Zero accumulator (4 doubles)

    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder         # Skip vector loop if n < 4

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1 # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0 # acc += x*y
    addq    $32, %rsi           # Advance x by 4*8 bytes
    addq    $32, %rdx           # Advance y by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    andq    $3, %rdi            # rdi = n % 4
    testq   %rdi, %rdi
    jz      .Lhsum              # No remainder

.Lscalar_loop:
    movsd   (%rsi), %xmm1       # Load x[i]
    mulsd   (%rdx), %xmm1       # x[i] * y[i]
    addsd   %xmm1, %xmm0        # Accumulate into low lane of ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 (4 lanes) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high 2 lanes to low 2 lanes
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add: xmm0[0] += xmm0[1]
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
