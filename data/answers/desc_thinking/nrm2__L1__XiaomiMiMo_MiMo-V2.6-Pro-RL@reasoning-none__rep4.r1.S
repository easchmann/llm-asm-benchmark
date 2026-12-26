    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: long n (number of elements)
    # rsi: const double *x (pointer to input array)

    # Initialize sum vector to 0.0
    vpxor   %ymm0, %ymm0, %ymm0

    cmp     $4, %rdi
    jl      .Lremainder_loop

    # limit = x + (n & ~3)
    mov     %rdi, %rcx
    and     $-4, %rcx
    lea     (%rsi, %rcx, 8), %rcx

.Lmain_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $32, %rsi
    cmp     %rcx, %rsi
    jb      .Lmain_loop

.Lremainder_loop:
    cmp     %rcx, %rsi
    jae     .Laccumulate

    vmovsd  (%rsi), %xmm2
    vfmadd231sd %xmm2, %xmm2, %xmm0

    add     $8, %rsi
    jmp     .Lremainder_loop

.Laccumulate:
    # Horizontal sum of the 4 doubles in ymm0

    # Extract upper 128 bits and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Sum the 2 doubles in xmm0 [s0, s1]
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper

    ret
