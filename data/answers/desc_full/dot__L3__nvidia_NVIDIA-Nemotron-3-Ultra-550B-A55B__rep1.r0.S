.section .text
.globl dot
.type dot, @function

dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Return: xmm0 = double

    mov     %rdi, %rcx            # rcx = n
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0

    cmp     $4, %rcx
    jl      .Lremainder           # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm1   # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $32, %rsi             # advance x by 4*8 bytes
    add     $32, %rdx             # advance y by 4*8 bytes
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lvector_loop

.Lremainder:
    vxorpd  %xmm1, %xmm1, %xmm1   # scalar remainder accumulator
    test    %rcx, %rcx
    jz      .Lhadd

    # Process 1st remainder element
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    dec     %rcx
    jz      .Lhadd
    add     $8, %rsi
    add     $8, %rdx

    # Process 2nd remainder element
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    dec     %rcx
    jz      .Lhadd
    add     $8, %rsi
    add     $8, %rdx

    # Process 3rd remainder element
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Lhadd:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm2   # high 128 bits
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of all 4 lanes
    # Add remainder sum
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
